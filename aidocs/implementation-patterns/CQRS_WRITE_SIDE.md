# CQRS Write Side Patterns

This file contains patterns for implementing write operations (Commands) using CQRS, cutting through all layers from API to Domain.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - CQRS architecture

---

## Overview

The write side of CQRS handles state changes through Commands. A complete write operation flows through:

1. **API Layer**: Controller receives HTTP request, maps to Command
2. **Contracts Layer**: Command definition with required properties
3. **Application Layer**: Command handler orchestrates business logic
4. **Domain Layer**: Aggregate executes business rules and raises events
5. **Infrastructure Layer**: DbContext persists changes and publishes events

---

## Command Definition (Contracts Layer)

**Purpose:** Define commands with required properties for API requests.

**When to Use:** All write operations in the Contracts project.

**Example:**

```csharp
namespace Orders.Contracts;

/// <summary>
/// Command to create a new order in the system.
/// </summary>
public sealed record CreateOrderCommand
{
    public required string CustomerId { get; init; }
    public required CreateOrderItemRequest[] Items { get; init; }
}

/// <summary>
/// Request for a single order item.
/// </summary>
public sealed record CreateOrderItemRequest
{
    public required string ProductId { get; init; }
    public required int Quantity { get; init; }
}
```

**Key Points:**
- **required modifier**: All mandatory properties
- **{get; init;}**: Immutable after construction
- **Property initialization**: Use object initializer syntax
- **Nullable for optional**: int?, string? for optional parameters

**Usage:**

```csharp
// With required properties
CreateOrderCommand command = new()
{
    CustomerId = "123",
    Items = items
};

// Compiler error if required property missing
var invalid = new CreateOrderCommand();  // ❌ Error: CustomerId required
```

---

## Result Type (Contracts Layer)

**Purpose:** Define result DTOs returned from commands.

**When to Use:** All result types in the Contracts project.

**Example:**

```csharp
namespace Orders.Contracts;

/// <summary>
/// Result returned when creating a new order.
/// </summary>
public sealed record CreateOrderResult
{
    public Guid OrderId { get; init; }
    public Guid CustomerId { get; init; }
    public string Status { get; init; } = string.Empty;
    public DateTime CreatedAt { get; init; }
}
```

**Key Points:**
- **NO required modifier**: Breaks JSON deserialization
- **Default values for reference types**: `= string.Empty`, `= []`
- **{get; init;}**: Immutable
- **Suffix with Result**: Clear naming

---

## Command Handler (Application Layer)

**Purpose:** Handle commands that change system state using Wolverine's static method pattern.

**When to Use:** For all write operations (create, update, delete).

**Example:**

```csharp
using Base.Domain.Result;
using Customers.Contracts;
using Orders.Contracts;
using Orders.Domain;
using Orders.Infrastructure;
using Wolverine;

namespace Orders.Application.Commands;

/// <summary>
/// Handles the CreateOrderCommand to create new orders in the system.
/// </summary>
public static class CreateOrderCommandHandler
{
    public static async Task<Result<CreateOrderResult>> Handle(
        CreateOrderCommand command,
        IOrderRepository orderRepository,
        OrdersDbContext dbContext,
        TimeProvider timeProvider,
        IMessageBus messageBus,
        CancellationToken cancellationToken)
    {
        Result<CustomerId> customerIdResult = CustomerId.FromString(command.CustomerId);
        if (customerIdResult.IsFailure)
            return customerIdResult.Error;

        GetCustomerQuery getCustomerQuery = new()
        {
            CustomerId = command.CustomerId
        };

        Result<CustomerDto> customerResult = await messageBus.InvokeAsync<Result<CustomerDto>>(
            getCustomerQuery,
            cancellationToken);

        if (customerResult.IsFailure)
            return customerResult.Error;

        DateTime now = timeProvider.GetUtcNow().UtcDateTime;
        Result<Order> orderResult = Order.Create(customerIdResult.Value, now);
        if (orderResult.IsFailure)
            return orderResult.Error;

        Order order = orderResult.Value;

        await orderRepository.AddAsync(order, cancellationToken);

        await dbContext.SaveChangesAsync(cancellationToken);

        return new CreateOrderResult
        {
            OrderId = order.Id.Value,
            CustomerId = order.CustomerId.Value,
            Status = order.Status.ToString(),
            CreatedAt = order.CreatedAt
        };
    }
}
```

**Key Points:**
- **Static class and method**: Wolverine convention
- **First parameter is the command**: Required for Wolverine discovery
- **Remaining parameters injected**: Repository, TimeProvider, IMessageBus, etc.
- **CancellationToken last**: Always last parameter
- **Return Result<T>**: Never throw exceptions for business errors
- **TimeProvider.GetUtcNow()**: Not DateTime.UtcNow (testability)
- **SaveChangesAsync**: Triggers domain event publishing in DbContext
- **IMessageBus.InvokeAsync**: For cross-module queries

---

## Aggregate Root Operations (Domain Layer)

**Purpose:** Execute business logic and maintain consistency within the aggregate boundary.

**When to Use:** For entities that are the root of a transactional boundary.

**Example:**

```csharp
using Base.Domain;
using Base.Domain.Result;

namespace Orders.Domain;

/// <summary>
/// Order aggregate root representing a customer's order with line items.
/// </summary>
public sealed class Order : AggregateRoot<OrderId>
{
    public static class Codes
    {
        public const string MaxItemsExceeded = "Order.MaxItemsExceeded";
        public const string ItemNotFound = "Order.ItemNotFound";
        public const string DuplicateItem = "Order.DuplicateItem";
    }

    private const int MAX_ITEMS = 50;
    private readonly List<OrderItem> _items = new();

    public CustomerId CustomerId { get; private set; }
    public OrderStatus Status { get; private set; }
    public DateTime CreatedAt { get; private set; }
    public DateTime? UpdatedAt { get; private set; }

    public IReadOnlyList<OrderItem> Items => _items.AsReadOnly();

    private Order(OrderId id, CustomerId customerId, DateTime createdAt) : base(id)
    {
        CustomerId = customerId;
        Status = OrderStatus.Pending;
        CreatedAt = createdAt;
        UpdatedAt = null;
    }

    public static Result<Order> Create(CustomerId customerId, DateTime createdAt)
    {
        var orderId = OrderId.New();
        var order = new Order(orderId, customerId, createdAt);

        order.AddDomainEvent(new OrderCreatedEvent(orderId, customerId, createdAt));

        return order;
    }

    /// <summary>
    /// Adds an item to the order.
    /// </summary>
    public Result<OrderItem> AddItem(ProductId productId, int quantity, Money price, DateTime addedAt)
    {
        if (_items.Count >= MAX_ITEMS)
            return new Error(Codes.MaxItemsExceeded,
                $"Cannot add more than {MAX_ITEMS} items to an order.", ErrorType.Validation);

        if (HasItem(productId))
            return new Error(Codes.DuplicateItem,
                "This product is already in the order.", ErrorType.Validation);

        var item = OrderItem.Create(OrderItemId.New(), productId, quantity, price);
        _items.Add(item);
        UpdatedAt = addedAt;

        AddDomainEvent(new ItemAddedEvent(Id, item.Id, productId, quantity, addedAt));

        return item;
    }

    /// <summary>
    /// Confirms the order, transitioning to Confirmed status.
    /// </summary>
    public Result Confirm(DateTime confirmedAt)
    {
        if (_items.Count == 0)
            return new Error("Order.NoItems", "Cannot confirm an empty order.", ErrorType.Validation);

        Status = OrderStatus.Confirmed;
        UpdatedAt = confirmedAt;

        AddDomainEvent(new OrderConfirmedEvent(Id, CustomerId, confirmedAt));

        return Result.Success();
    }

    private OrderItem? FindItem(OrderItemId itemId) => _items.FirstOrDefault(i => i.Id == itemId);
    private bool HasItem(ProductId productId) => _items.Any(i => i.ProductId == productId);
}
```

**Key Points:**
- **Inherit from AggregateRoot<TId>**: Provides domain event management
- **Private constructor**: Force use of static factory method
- **Static Create method**: Initializes and publishes creation event
- **Business methods**: Add/Remove items, Confirm order
- **AddDomainEvent**: Called after successful state change
- **Result pattern**: All operations return Result or Result<T>
- **Private fields, public properties**: Encapsulation
- **IReadOnlyList**: Expose collections safely
- **DateTime parameters**: Passed in for testability (not DateTime.UtcNow)

**Common Mistakes:**
- Using public constructor
- Not publishing domain events
- Using DateTime.UtcNow instead of parameter
- Exposing mutable collections

---

## DbContext with Domain Event Publishing (Infrastructure Layer)

**Purpose:** Automatically publish domain events after successful database save.

**When to Use:** Every module's DbContext that works with aggregates.

**Complete Example:**

```csharp
using Base.Domain;
using Microsoft.EntityFrameworkCore;
using Orders.Application.Ports;
using Orders.Domain;
using Orders.Infrastructure.Configurations;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Wolverine;

namespace Orders.Infrastructure;

/// <summary>
/// Database context for the Orders module, configured for PostgreSQL with the 'Orders' schema.
/// </summary>
public sealed class OrdersDbContext : DbContext, IOrdersQueryContext
{
    private const int NoChanges = 0;
    private readonly IMessageBus? _messageBus;

    public OrdersDbContext(DbContextOptions<OrdersDbContext> options, IMessageBus? messageBus = null)
        : base(options)
    {
        _messageBus = messageBus;
    }

    public DbSet<Order> Orders => Set<Order>();

    IQueryable<Order> IOrdersQueryContext.Orders => Orders.AsNoTracking();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);
        modelBuilder.ApplyConfiguration(new OrderEntityConfiguration());
        modelBuilder.HasDefaultSchema("Orders");
    }

    public override async Task<int> SaveChangesAsync(CancellationToken cancellationToken = default)
    {
        List<IDomainEvent> unpublishedDomainEvents = GetUnpublishedDomainEvents();
        int changesSaved = await base.SaveChangesAsync(cancellationToken);
        await PublishDomainEventsIfSuccessful(changesSaved, unpublishedDomainEvents);
        return changesSaved;
    }

    private List<IDomainEvent> GetUnpublishedDomainEvents()
    {
        return ChangeTracker
            .Entries<AggregateRoot<OrderId>>()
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

## Repository Implementation (Infrastructure Layer)

**Purpose:** Implement repository interface for aggregate persistence.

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
}
```

**Key Points:**
- **internal sealed**: Repository implementations should not be public
- **Include() for navigation properties**: Eager load owned entities
- **SaveChangesAsync**: Delegates to DbContext (triggers event publishing)

---

## API Endpoint (API Layer)

**Purpose:** Orchestrate HTTP requests by mapping to commands and handling responses.

**When to Use:** Every REST API write endpoint (POST, PUT, PATCH, DELETE).

**Example:**

```csharp
using Base.Domain.Result;
using Microsoft.AspNetCore.Mvc;
using Orders.Contracts;
using Wolverine;

namespace ApiHost.Orders;

/// <summary>
/// REST API controller for order management operations.
/// </summary>
[ApiController]
[Route("api/v1/orders")]
[Produces("application/json")]
public class OrderController : ControllerBase
{
    private readonly IMessageBus _messageBus;

    public OrderController(IMessageBus messageBus)
    {
        _messageBus = messageBus;
    }

    [HttpPost]
    [ProducesResponseType(typeof(CreateOrderApiResponse), StatusCodes.Status201Created)]
    [ProducesResponseType(typeof(ValidationProblemDetails), StatusCodes.Status400BadRequest)]
    [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status500InternalServerError)]
    public async Task<IActionResult> CreateOrder([FromBody] CreateOrderApiRequest request)
    {
        CreateOrderCommand command = new()
        {
            CustomerId = request.CustomerId,
            Items = request.Items
        };

        Result<CreateOrderResult> result = await _messageBus.InvokeAsync<Result<CreateOrderResult>>(command);

        if (result.IsSuccess)
        {
            CreateOrderApiResponse response = ToApiResponse(result.Value);

            return CreatedAtAction(
                nameof(GetOrder),
                new { id = response.Id },
                response);
        }

        return HandleError(result.Error);
    }
}
```

**API Structures File:**

```csharp
namespace ApiHost.Orders;

// Request DTOs

/// <summary>
/// API request model for creating a new order.
/// </summary>
public sealed record CreateOrderApiRequest(
    string CustomerId,
    OrderItemApiRequest[] Items);

/// <summary>
/// API request model for an order item.
/// </summary>
public sealed record OrderItemApiRequest(
    string ProductId,
    int Quantity);

// Response DTOs

/// <summary>
/// API response model for creating an order.
/// </summary>
public sealed record CreateOrderApiResponse(
    string Id,
    string CustomerId,
    string Status,
    DateTime CreatedAt);
```

**Key Points:**
- **Thin controller**: Only mapping and orchestration
- **IMessageBus dependency**: Send commands through message bus
- **ProducesResponseType**: Document responses for OpenAPI
- **CreatedAtAction**: For POST endpoints
- **Separate ApiStructures file**: Better organization

---
