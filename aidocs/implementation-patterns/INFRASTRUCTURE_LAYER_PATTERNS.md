# Infrastructure Layer Patterns

This file contains patterns for implementing database access, EF Core configurations, repositories, and external service adapters.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - Clean Architecture and ports/adapters

---



### DbContext with Domain Event Publishing

**Purpose:** Automatically publish domain events after successful database save.

**When to Use:** Every module's DbContext that works with aggregates.

**Complete Example:**

```csharp
using Base.Domain;
using Microsoft.EntityFrameworkCore;
using Orders.Domain;
using Orders.Infrastructure.Configurations;
using Wolverine;

namespace Orders.Infrastructure;

/// <summary>
/// Database context for the Orders module, configured for PostgreSQL with the 'Orders' schema.
/// </summary>
public sealed class OrdersDbContext : DbContext
{
    private const int NoChanges = 0;
    private readonly IMessageBus? _messageBus;

    public OrdersDbContext(DbContextOptions<OrdersDbContext> options, IMessageBus? messageBus = null)
        : base(options)
    {
        _messageBus = messageBus;
    }

    public DbSet<Order> Orders => Set<Order>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        // Apply entity configurations
        modelBuilder.ApplyConfiguration(new OrderEntityConfiguration());

        // Set default schema for this module
        modelBuilder.HasDefaultSchema("Orders");
    }

    public override async Task<int> SaveChangesAsync(CancellationToken cancellationToken = default)
    {
        // 1. Collect unpublished domain events from aggregate roots BEFORE saving
        List<IDomainEvent> unpublishedDomainEvents = GetUnpublishedDomainEvents();

        // 2. Save changes to database
        int changesSaved = await base.SaveChangesAsync(cancellationToken);

        // 3. Publish domain events only if save was successful
        await PublishDomainEventsIfSuccessful(changesSaved, unpublishedDomainEvents);

        return changesSaved;
    }

    private List<IDomainEvent> GetUnpublishedDomainEvents()
    {
        return ChangeTracker
            .Entries<AggregateRoot<OrderId>>()  // Get all aggregate roots
            .Where(entry => entry.Entity.GetDomainEvents().Count != 0)
            .SelectMany(entry => entry.Entity.GetDomainEvents())
            .ToList();
    }

    private async Task PublishDomainEventsIfSuccessful(int changesSaved, List<IDomainEvent> domainEvents)
    {
        if (changesSaved == NoChanges || _messageBus is null)
            return;

        await PublishDomainEvents(domainEvents);
        ClearDomainEventsFromAggregateRoots();
    }

    private async Task PublishDomainEvents(List<IDomainEvent> domainEvents)
    {
        foreach (IDomainEvent domainEvent in domainEvents)
        {
            await _messageBus!.PublishAsync(domainEvent);
        }
    }

    private void ClearDomainEventsFromAggregateRoots()
    {
        IEnumerable<AggregateRoot<OrderId>> aggregateRoots = ChangeTracker
            .Entries<AggregateRoot<OrderId>>()
            .Select(entry => entry.Entity);

        foreach (AggregateRoot<OrderId> aggregateRoot in aggregateRoots)
        {
            aggregateRoot.ClearDomainEvents();
        }
    }
}
```

**Key Points:**
- **IMessageBus? nullable**: Can be null during migrations
- **Collect events BEFORE save**: Events reference uncommitted state
- **Publish AFTER save**: Only if database save succeeded
- **Clear events after publish**: Prevent duplicate publishing
- **Override SaveChangesAsync**: Not SaveChanges (async is standard)
- **Schema per module**: HasDefaultSchema("ModuleName")

**Common Mistakes:**
- Publishing events before save (transaction rollback leaves orphan events)
- Not clearing events after publish
- Making IMessageBus required (breaks migrations)

---

### EF Core Entity Configuration

**Purpose:** Configure EF Core entity mapping, including value object conversions and owned entities.

**When to Use:** Every aggregate root needs an IEntityTypeConfiguration.

**Complete Example:**

```csharp
using Base.Infrastructure.Extensions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Orders.Domain;

namespace Orders.Infrastructure.Configurations;

/// <summary>
/// EF Core entity configuration for the Order aggregate root.
/// </summary>
internal sealed class OrderEntityConfiguration : IEntityTypeConfiguration<Order>
{
    public void Configure(EntityTypeBuilder<Order> builder)
    {
        // Table and schema configuration with constraints
        builder.ToTable("Orders", "Orders", t =>
        {
            // Database-level constraints for data integrity
            t.HasCheckConstraint("CK_Orders_CustomerId_NotEmpty",
                "\"CustomerId\" != '00000000-0000-0000-0000-000000000000'");

            t.HasCheckConstraint("CK_Orders_Id_NotEmpty",
                "\"Id\" != '00000000-0000-0000-0000-000000000000'");
        });

        // Primary key
        builder.HasKey(o => o.Id);

        // Strongly-typed ID conversion
        builder.Property(o => o.Id)
            .HasConversion(
                id => id.Value,  // To database (Guid)
                guid => OrderId.FromGuid(guid)
                    .GetValueOrThrow($"Invalid OrderId found in database: {guid}"))  // From database
            .HasColumnName("Id");

        // Foreign key ID conversion
        builder.Property(o => o.CustomerId)
            .HasConversion(
                customerId => customerId.Value,
                guid => CustomerId.FromGuid(guid)
                    .GetValueOrThrow($"Invalid CustomerId found in database: {guid}"))
            .HasColumnName("CustomerId")
            .IsRequired();

        // Enum conversion (store as string for readability)
        builder.Property(o => o.Status)
            .HasConversion<string>()
            .HasColumnName("Status")
            .HasMaxLength(20)
            .IsRequired();

        // DateTime configuration (PostgreSQL timestamptz)
        builder.Property(o => o.CreatedAt)
            .HasColumnName("CreatedAt")
            .HasColumnType("timestamptz")
            .IsRequired();

        builder.Property(o => o.UpdatedAt)
            .HasColumnName("UpdatedAt")
            .HasColumnType("timestamptz");

        // Configure owned entities (OrderItem)
        builder.OwnsMany(o => o.Items, itemBuilder =>
        {
            itemBuilder.ToTable("OrderItems", "Orders", t =>
            {
                t.HasCheckConstraint("CK_OrderItems_Quantity_Positive",
                    "\"Quantity\" > 0");
            });

            // Composite key (OrderItem.Id + Order.Id)
            itemBuilder.WithOwner().HasForeignKey("OrderId");
            itemBuilder.HasKey("Id", "OrderId");

            itemBuilder.Property(i => i.Id)
                .HasConversion(
                    id => id.Value,
                    guid => OrderItemId.FromGuid(guid)
                        .GetValueOrThrow($"Invalid OrderItemId: {guid}"))
                .HasColumnName("Id");

            itemBuilder.Property(i => i.ProductId)
                .HasConversion(
                    productId => productId.Value,
                    guid => ProductId.FromGuid(guid)
                        .GetValueOrThrow($"Invalid ProductId: {guid}"))
                .HasColumnName("ProductId")
                .IsRequired();

            itemBuilder.Property(i => i.Quantity)
                .HasColumnName("Quantity")
                .IsRequired();

            // Complex value object (Money)
            itemBuilder.OwnsOne(i => i.Price, priceBuilder =>
            {
                priceBuilder.Property(p => p.Amount)
                    .HasColumnName("PriceAmount")
                    .HasColumnType("decimal(18,2)")
                    .IsRequired();

                priceBuilder.Property(p => p.Currency)
                    .HasConversion<string>()
                    .HasColumnName("PriceCurrency")
                    .HasMaxLength(3)
                    .IsRequired();
            });
        });

        // Indexes for performance
        builder.HasIndex(o => o.CustomerId)
            .HasDatabaseName("IX_Orders_CustomerId");

        builder.HasIndex(o => o.CreatedAt)
            .HasDatabaseName("IX_Orders_CreatedAt");

        builder.HasIndex(o => o.Status)
            .HasDatabaseName("IX_Orders_Status");

        // Optimistic concurrency control
        builder.Property<byte[]>("Version")
            .IsRowVersion()
            .HasColumnName("Version");
    }
}
```

**Key Points:**
- **Value object conversions**: id => id.Value and guid => Id.FromGuid(guid)
- **GetValueOrThrow extension**: Unwrap Result or throw (database should be valid)
- **Check constraints**: Database-level validation for data integrity
- **Owned entities**: OwnsMany for collections, OwnsOne for value objects
- **Composite keys**: For owned entities with their own ID
- **Enum as string**: More readable in database than int
- **timestamptz**: PostgreSQL timestamp with time zone
- **Indexes**: On foreign keys and frequently queried columns
- **Row version**: Optimistic concurrency control

**Common Mistakes:**
- Forgetting conversions for strongly-typed IDs
- Not using GetValueOrThrow (database read throws unclear error)
- Forgetting indexes on foreign keys
- Using int for enums (less readable)

---

### Repository Implementation

**Purpose:** Implement repository interface for aggregate persistence and querying.

**When to Use:** Every aggregate root needs a repository implementation.

**Example:**

```csharp
using Base.Domain;
using Microsoft.EntityFrameworkCore;
using Orders.Domain;

namespace Orders.Infrastructure;

/// <summary>
/// Entity Framework implementation of the IOrderRepository.
/// </summary>
internal sealed class OrderRepository : IOrderRepository
{
    private readonly OrdersDbContext _context;

    public OrderRepository(OrdersDbContext context)
    {
        _context = context;
    }

    public async Task<Order?> GetByIdAsync(OrderId id, CancellationToken cancellationToken = default)
    {
        return await _context.Orders
            .Include(o => o.Items)  // Eager load owned entities
            .FirstOrDefaultAsync(o => o.Id == id, cancellationToken);
    }

    public async Task<IReadOnlyList<Order>> GetByCustomerIdAsync(
        CustomerId customerId,
        CancellationToken cancellationToken = default)
    {
        List<Order> orders = await _context.Orders
            .Include(o => o.Items)
            .Where(o => o.CustomerId == customerId)
            .OrderByDescending(o => o.CreatedAt)
            .ToListAsync(cancellationToken);

        return orders.AsReadOnly();
    }

    public async Task<PagedResult<Order>> FindOrdersAsync(
        OrderQueryCriteria criteria,
        CancellationToken cancellationToken = default)
    {
        IQueryable<Order> query = _context.Orders
            .Include(o => o.Items);

        // Apply filters
        if (criteria.CustomerIdFilter.HasValue)
            query = query.Where(o => o.CustomerId == criteria.CustomerIdFilter.Value);

        if (criteria.StatusFilter.HasValue)
            query = query.Where(o => o.Status == criteria.StatusFilter.Value);

        // Apply sorting
        query = criteria.SortBy switch
        {
            OrdersSortBy.CreatedAt => criteria.Ascending
                ? query.OrderBy(o => o.CreatedAt)
                : query.OrderByDescending(o => o.CreatedAt),
            OrdersSortBy.Status => criteria.Ascending
                ? query.OrderBy(o => o.Status)
                : query.OrderByDescending(o => o.Status),
            _ => query.OrderByDescending(o => o.CreatedAt)
        };

        // Get total count before pagination
        int totalCount = await query.CountAsync(cancellationToken);

        // Apply pagination
        List<Order> items = await query
            .Skip(criteria.PagingParameters.Skip)
            .Take(criteria.PagingParameters.Limit)
            .ToListAsync(cancellationToken);

        return PagedResult<Order>.Create(items, totalCount, criteria.PagingParameters);
    }

    public async Task AddAsync(Order order, CancellationToken cancellationToken = default)
    {
        await _context.Orders.AddAsync(order, cancellationToken);
    }

    public Task UpdateAsync(Order order, CancellationToken cancellationToken = default)
    {
        _context.Orders.Update(order);
        return Task.CompletedTask;
    }

    public async Task DeleteAsync(OrderId id, CancellationToken cancellationToken = default)
    {
        Order? order = await _context.Orders.FindAsync(new object[] { id }, cancellationToken);
        if (order != null)
        {
            _context.Orders.Remove(order);
        }
    }

    public async Task<bool> ExistsAsync(OrderId id, CancellationToken cancellationToken = default)
    {
        return await _context.Orders.AnyAsync(o => o.Id == id, cancellationToken);
    }

    public async Task SaveChangesAsync(CancellationToken cancellationToken = default)
    {
        await _context.SaveChangesAsync(cancellationToken);
    }
}
```

**Key Points:**
- **internal sealed**: Repository implementations should not be public
- **Include() for navigation properties**: Eager load owned entities
- **QueryCriteria pattern**: For complex queries
- **PagedResult**: For pagination support
- **SaveChangesAsync**: Delegates to DbContext (triggers event publishing)
- **AsReadOnly()**: Return immutable collections

---

### Adapter Implementation

**Purpose:** Implement port interface to integrate with external services.

**When to Use:** For any external service integration (email, payment, AI, etc.).

**Example:**

```csharp
using Orders.Application.Ports;
using Base.Domain.Result;

namespace Orders.Infrastructure;

/// <summary>
/// SendGrid implementation of the email sender port.
/// </summary>
internal sealed class SendGridAdapter : IEmailSenderPort
{
    private readonly string _apiKey;

    public SendGridAdapter(IConfiguration configuration)
    {
        _apiKey = configuration["SendGrid:ApiKey"]
            ?? throw new Exception("SendGrid API key not configured");
    }

    public async Task<Result> SendOrderConfirmationAsync(
        string toEmail,
        string orderNumber,
        CancellationToken cancellationToken = default)
    {
        try
        {
            // SendGrid-specific implementation
            var client = new SendGridClient(_apiKey);
            var message = new SendGridMessage
            {
                From = new EmailAddress("orders@company.com", "Order System"),
                Subject = $"Order Confirmation - {orderNumber}",
                PlainTextContent = $"Your order {orderNumber} has been confirmed."
            };
            message.AddTo(toEmail);

            var response = await client.SendEmailAsync(message, cancellationToken);

            if (!response.IsSuccessStatusCode)
            {
                return new Error(
                    "EmailSender.SendFailed",
                    $"Failed to send email: {response.StatusCode}",
                    ErrorType.Failure);
            }

            return Result.Success();
        }
        catch (Exception ex)
        {
            return new Error(
                "EmailSender.Exception",
                $"Email sending exception: {ex.Message}",
                ErrorType.Failure);
        }
    }
}
```

**Key Points:**
- **internal sealed**: Adapters are implementation details
- **Naming**: {Technology}Adapter (SendGridAdapter, StripeAdapter)
- **Configuration injection**: Get settings from IConfiguration
- **Result pattern**: Return Result for error handling
- **Try-catch**: Convert exceptions to Result

---

### Cross-Module Data Adapter

**Purpose:** Fetch data from another module via message bus and convert to local format.

**When to Use:** When one module needs read-only access to another module's data.

**Example:**

```csharp
using AiSuggestions.Application.Ports;
using AiSuggestions.Domain;
using Base.Domain.Result;
using Orders.Contracts;
using Wolverine;

namespace AiSuggestions.Infrastructure;

/// <summary>
/// Adapter that fetches Order data from the Orders module via message bus.
/// </summary>
internal sealed class OrderDataAdapter : IOrderDataPort
{
    private readonly IMessageBus _messageBus;

    public OrderDataAdapter(IMessageBus messageBus)
    {
        _messageBus = messageBus;
    }

    public async Task<OrderSnapshot?> GetOrderSnapshotAsync(
        OrderId orderId,
        string customerId,
        CancellationToken cancellationToken = default)
    {
        // Query the Orders module via message bus
        var query = new GetOrderQuery
        {
            OrderId = orderId.Value.ToString(),
            CustomerId = customerId
        };

        try
        {
            Result<OrderDetailDto> result = await _messageBus.InvokeAsync<Result<OrderDetailDto>>(
                query,
                cancellationToken);

            if (result.IsFailure)
                return null;  // Graceful failure

            // Convert to local snapshot format
            return ConvertToSnapshot(result.Value);
        }
        catch
        {
            return null;  // Graceful failure
        }
    }

    private static OrderSnapshot? ConvertToSnapshot(OrderDetailDto orderDetail)
    {
        var orderId = new OrderId(orderDetail.Id);
        List<OrderItemSnapshot> itemSnapshots = orderDetail.Items
            .Select(item => OrderItemSnapshot.Create(
                new OrderItemId(item.Id),
                item.ProductName,
                item.Quantity))
            .Where(result => result.IsSuccess)
            .Select(result => result.Value)
            .ToList();

        Result<OrderSnapshot> snapshotResult = OrderSnapshot.Create(
            orderId,
            orderDetail.Status,
            itemSnapshots);

        return snapshotResult.IsSuccess ? snapshotResult.Value : null;
    }
}
```

**Key Points:**
- **IMessageBus.InvokeAsync**: For synchronous cross-module calls
- **Graceful failure**: Return null on error (don't throw)
- **Snapshot pattern**: Convert external DTO to local value object
- **Try-catch**: Handle any message bus errors
- **Local ID types**: Redefine ID types in local module

---

