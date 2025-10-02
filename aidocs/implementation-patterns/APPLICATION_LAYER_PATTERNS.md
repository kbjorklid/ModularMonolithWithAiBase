# Application Layer Patterns

This file contains patterns for implementing command/query handlers and cross-module communication using Wolverine.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - CQRS and messaging architecture

---

### Command Handler (Wolverine)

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

### Query Context Interface

**Purpose:** To define a strict, read-only contract for query handlers, ensuring they only have access to querying capabilities and are decoupled from the write-side DbContext.

**When to Use:** For every module that requires read operations. Each module should define its own query context interface in its Application layer, which query handlers will depend on instead of the full DbContext or a repository.

**Example:**

1. Interface Definition (Application Layer) - This interface defines the queryable properties. It lives in the Application layer, often in a Ports or Abstractions folder.

```csharp
// Location: {ModuleName}.Application/Ports/I{ModuleName}QueryContext.cs

using {ModuleName}.Domain;
using System.Linq;

namespace {ModuleName}.Application.Ports;

/// <summary>
/// Defines a read-only data access contract for Order queries.
/// </summary>
public interface IOrdersQueryContext
{
    IQueryable<Order> Orders { get; }
}
```

2. Interface Implementation (Infrastructure Layer) - The module's DbContext implements the interface. Using an explicit implementation with AsNoTracking() is the best practice for performance.

```csharp
// Location: {ModuleName}.Infrastructure/{ModuleName}DbContext.cs

using Microsoft.EntityFrameworkCore;
using {ModuleName}.Application.Ports; // Reference to the interface
// ... other usings

public sealed class OrdersDbContext : DbContext, IOrdersQueryContext
{
// ... existing DbContext properties and methods

    // Explicitly implement the IQueryContext interface for read-only, non-tracked queries
    IQueryable<Order> IOrdersQueryContext.Orders => Orders.AsNoTracking();

    // ...
}
```

3. Dependency Injection Registration (Infrastructure Layer) - The interface is registered against the DbContext implementation in the module's ServiceCollectionExtensions.

```csharp
// Location: {ModuleName}.Infrastructure/ServiceCollectionExtensions.cs

public static class ServiceCollectionExtensions
{
public static IServiceCollection AddOrdersInfrastructureServices(
this IServiceCollection services,
string connectionString)
{
services.AddDbContext<OrdersDbContext>(options =>
options.UseNpgsql(connectionString));

        // ... other registrations

        // Register a dedicated, read-only query context for the read-side
        services.AddScoped<IOrdersQueryContext>(provider =>
            provider.GetRequiredService<OrdersDbContext>());

        return services;
    }
}
```


---

### Query Handler (Wolverine)

**Purpose:** Handle queries that read data using CQRS pattern (bypass domain model for performance).

**When to Use:** For all read operations that return DTOs.

**Example:**

```csharp
using Base.Application;
using Base.Contracts;
using Base.Domain;
using Base.Domain.Result;
using Microsoft.EntityFrameworkCore;
using Orders.Application.Helpers;
using Orders.Contracts;
using Orders.Domain;
using Orders.Infrastructure;

namespace Orders.Application.Queries;

/// <summary>
/// Handles the GetOrdersQuery to retrieve paginated orders.
/// </summary>
public static class GetOrdersQueryHandler
{
    public static async Task<Result<GetOrdersResult>> Handle(
        GetOrdersQuery query,
        IOrdersQueryContext queryContext,
        CancellationToken cancellationToken)
    {
        Result<CustomerId> customerIdResult = CustomerId.FromString(query.CustomerId);
        if (customerIdResult.IsFailure)
            return customerIdResult.Error;

        Result<PagingParameters> pagingResult = PaginationHelpers.CreatePagingParameters(
            query.Page,
            query.Limit);
        if (pagingResult.IsFailure)
            return pagingResult.Error;

        Result<(OrdersSortBy sortBy, bool ascending)> sortResult =
            OrdersSortParameterParser.Parse(query.Sort);
        if (sortResult.IsFailure)
            return sortResult.Error;

        Result<OrderQueryCriteria> criteriaResult = OrderQueryCriteria
            .Builder(pagingResult.Value)
            .WithCustomerIdFilter(customerIdResult.Value)
            .WithSortBy(sortResult.Value.sortBy, sortResult.Value.ascending)
            .Build();

        if (criteriaResult.IsFailure)
            return criteriaResult.Error;
            
        // Build the query using IQueryable against the DbContext
        IQueryable<Order> queryable = queryContext.Orders;

        // Apply filters
        if (criteriaResult.Value.CustomerIdFilter.HasValue)
            queryable = queryable.Where(o => o.CustomerId == criteriaResult.Value.CustomerIdFilter.Value);

        if (criteriaResult.Value.StatusFilter.HasValue)
            queryable = queryable.Where(o => o.Status == criteriaResult.Value.StatusFilter.Value);

        // Apply sorting
        queryable = criteriaResult.Value.SortBy switch
        {
            OrdersSortBy.CreatedAt => criteriaResult.Value.Ascending
                ? queryable.OrderBy(o => o.CreatedAt)
                : queryable.OrderByDescending(o => o.CreatedAt),
            OrdersSortBy.Status => criteriaResult.Value.Ascending
                ? queryable.OrderBy(o => o.Status)
                : queryable.OrderByDescending(o => o.Status),
            _ => queryable.OrderByDescending(o => o.CreatedAt)
        };

        // Get total count before pagination
        int totalCount = await queryable.CountAsync(cancellationToken);

        // Apply pagination and project directly to DTOs
        var orderDtos = await queryable
            .Skip(criteriaResult.Value.PagingParameters.Skip)
            .Take(criteriaResult.Value.PagingParameters.Limit)
            .Select(o => new OrderSummaryDto(
                o.Id.Value,
                o.CustomerId.Value,
                o.Status.ToString(),
                o.Items.Count,
                o.CreatedAt,
                o.UpdatedAt))
            .ToListAsync(cancellationToken);

        var pagedResult = PagedResult<OrderSummaryDto>.Create(orderDtos, totalCount, criteriaResult.Value.PagingParameters);
        PaginationInfo paginationInfo = PaginationHelpers.CreatePaginationInfo(pagedResult);

        return new GetOrdersResult(orderDtos.AsReadOnly(), paginationInfo);
    }
}
```

**Key Points:**
- **Static method**: Wolverine convention
- **Query is first parameter**: Required for discovery
- **No domain model mutations**: Read-only operation
- **Direct projection to DTOs**: Bypass domain model for performance
- **QueryCriteria pattern**: Encapsulate complex query logic
- **Return Result<T>**: Consistent error handling

**Common Mistakes:**
- Trying to use domain logic in queries (CQRS violation)
- Not validating query parameters
- Forgetting pagination

---

### Domain-to-Integration Event Handler

**Purpose:** Convert internal domain events to public integration events for cross-module communication.

**When to Use:** When domain events need to be published to other modules.

**File Organization:**
- **Location:** `{ModuleName}.Application/DomainToIntegrationEventHandlers.cs`
- **Single file:** All converters for the module in one file

**Example:**

```csharp
using Microsoft.Extensions.Logging;
using Orders.Contracts;
using Orders.Domain;
using Wolverine;

namespace Orders.Application;

/// <summary>
/// Contains handlers that convert domain events to integration events for inter-module communication.
/// </summary>
public class DomainToIntegrationEventHandlers
{
    public static async Task Handle(
        OrderConfirmedEvent domainEvent,
        IMessageBus bus,
        ILogger<DomainToIntegrationEventHandlers> logger)
    {
        logger.LogDebug("Converting domain event to integration event for Order {OrderId}",
            domainEvent.OrderId);

        OrderConfirmedIntegrationEvent integrationEvent = new(
            domainEvent.OccurredOn,
            domainEvent.OrderId.ToString(),
            domainEvent.CustomerId.ToString());

        await bus.PublishAsync(integrationEvent);

        logger.LogDebug("Published OrderConfirmedIntegrationEvent for Order {OrderId}",
            domainEvent.OrderId);
    }

    public static async Task Handle(
        OrderCreatedEvent domainEvent,
        IMessageBus bus,
        ILogger<DomainToIntegrationEventHandlers> logger)
    {
        logger.LogDebug("Converting OrderCreatedEvent to integration event");

        OrderCreatedIntegrationEvent integrationEvent = new(
            domainEvent.OccurredOn,
            domainEvent.OrderId.ToString(),
            domainEvent.CustomerId.ToString());

        await bus.PublishAsync(integrationEvent);

        logger.LogDebug("Published OrderCreatedIntegrationEvent");
    }
}
```

**Corresponding IntegrationEvents.cs in Contracts:**

```csharp
using Base.Contracts;

namespace Orders.Contracts;

public sealed record OrderConfirmedIntegrationEvent(
    DateTime OccurredOn,
    string OrderId,
    string CustomerId) : IntegrationEvent(OccurredOn);

public sealed record OrderCreatedIntegrationEvent(
    DateTime OccurredOn,
    string OrderId,
    string CustomerId) : IntegrationEvent(OccurredOn);
```

**Key Points:**
- **Single class per module**: All converters in one file
- **Static Handle methods**: Wolverine discovery pattern
- **IMessageBus.PublishAsync**: Publish integration events
- **String IDs in integration events**: Cross-module doesn't need strongly-typed IDs
- **Integration events in Contracts**: Public API of the module

---

### Integration Event Handler

**Purpose:** Handle integration events from other modules while maintaining domain consistency.

**When to Use:** When one module needs to react to events from another module.

**Example (Maintaining Consistency):**

```csharp
using Base.Domain.Result;
using Microsoft.Extensions.Logging;
using Orders.Application.Ports; // For IOrdersQueryContext
using Orders.Domain;
using Orders.Infrastructure; // For OrdersDbContext
using Customers.Contracts;

namespace Orders.Application;

/// <summary>
/// Handles the CustomerDeletedIntegrationEvent to cascade deletion to orders.
/// This handler follows the strict CQRS pattern by separating the read and write operations.
/// </summary>
public static class CustomerDeletedIntegrationEventHandler
{
    public static async Task Handle(
        CustomerDeletedIntegrationEvent integrationEvent,
        IOrdersQueryContext queryContext,       // Dependency for the "Read" phase
        IOrderRepository orderRepository,        // Dependency for the "Write" phase
        OrdersDbContext dbContext,               // Dependency for the Unit of Work
        TimeProvider timeProvider,
        ILogger<CustomerDeletedIntegrationEventHandler> logger,
        CancellationToken cancellationToken)
    {
        logger.LogInformation("Processing customer deletion for {CustomerId}",
            integrationEvent.CustomerId);

        Result<CustomerId> customerIdResult = CustomerId.FromString(integrationEvent.CustomerId);
        if (customerIdResult.IsFailure)
        {
            logger.LogWarning("Failed to parse CustomerId: {Error}", customerIdResult.Error);
            return;
        }

        // 1. READ PHASE: Perform a lightweight query to get only the IDs of affected orders.
        // This uses the read-side context and does not load full aggregates.
        List<OrderId> orderIdsToDelete = await queryContext.Orders
            .Where(o => o.CustomerId == customerIdResult.Value)
            .Select(o => o.Id)
            .ToListAsync(cancellationToken);

        if (orderIdsToDelete.Count == 0)
        {
            logger.LogInformation("No orders found for customer {CustomerId}",
                integrationEvent.CustomerId);
            return;
        }

        DateTime deletedAt = timeProvider.GetUtcNow().UtcDateTime;

        // 2. WRITE PHASE: Loop through the IDs and process each aggregate individually.
        foreach (OrderId orderId in orderIdsToDelete)
        {
            // Load the full aggregate using the write-side repository.
            Order? order = await orderRepository.GetByIdAsync(orderId, cancellationToken);

            if (order is null)
            {
                // Order might have been deleted by another process; this is not an error.
                logger.LogWarning("Order {OrderId} not found while processing customer deletion.", orderId);
                continue;
            }

            // Execute domain logic. This ensures business rules are run and domain events are raised.
            order.MarkAsDeleted(deletedAt);

            // Tell the repository to delete the aggregate.
            await orderRepository.DeleteAsync(order.Id, cancellationToken);
        }

        // 3. COMMIT: Save all changes in a single transaction.
        // This call also triggers the publishing of any domain events raised by order.MarkAsDeleted().
        await dbContext.SaveChangesAsync(cancellationToken);

        logger.LogInformation("Successfully deleted {Count} orders for customer {CustomerId}",
            orderIdsToDelete.Count, integrationEvent.CustomerId);
    }
}
```

**❌ INCORRECT Pattern (Bypassing Domain):**

```csharp
// ❌ DON'T DO THIS - bypasses domain events
public static async Task Handle(
    CustomerDeletedIntegrationEvent integrationEvent,
    IOrderRepository orderRepository)
{
    // This bypasses domain events - creates inconsistent state!
    int deletedCount = await orderRepository.DeleteByCustomerIdAsync(customerId);
    await orderRepository.SaveChangesAsync(); // No domain events published!
}
```

**Key Points:**
- **Always load aggregates**: Don't use bulk operations
- **Call domain methods**: MarkAsDeleted(), Cancel(), etc.
- **Domain events published**: Via SaveChangesAsync in DbContext
- **Performance trade-off**: N+1 queries acceptable for consistency
- **Error handling**: Log failures, don't throw
- **TimeProvider parameter**: For consistent timestamps


