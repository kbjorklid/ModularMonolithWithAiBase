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
using Orders.Contracts;
using Orders.Domain;
using Customers.Contracts;  // Cross-module reference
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
        await orderRepository.SaveChangesAsync(cancellationToken);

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

### Query Handler (Wolverine)

**Purpose:** Handle queries that read data using CQRS pattern (bypass domain model for performance).

**When to Use:** For all read operations that return DTOs.

**Example:**

```csharp
using Base.Application;
using Base.Contracts;
using Base.Domain;
using Base.Domain.Result;
using Orders.Application.Helpers;
using Orders.Contracts;
using Orders.Domain;

namespace Orders.Application.Queries;

/// <summary>
/// Handles the GetOrdersQuery to retrieve paginated orders.
/// </summary>
public static class GetOrdersQueryHandler
{
    public static async Task<Result<GetOrdersResult>> Handle(
        GetOrdersQuery query,
        IOrderRepository repository,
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

        PagedResult<Order> pagedResult = await repository.FindOrdersAsync(
            criteriaResult.Value,
            cancellationToken);

        var orderDtos = pagedResult.Data
            .Select(o => new OrderSummaryDto(
                o.Id.Value,
                o.CustomerId.Value,
                o.Status.ToString(),
                o.Items.Count,
                o.CreatedAt,
                o.UpdatedAt))
            .ToList();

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
using Orders.Domain;
using Customers.Contracts;

namespace Orders.Application;

/// <summary>
/// Handles the CustomerDeletedIntegrationEvent to cascade deletion to orders.
/// </summary>
public class CustomerDeletedIntegrationEventHandler
{
    public static async Task Handle(
        CustomerDeletedIntegrationEvent integrationEvent,
        IOrderRepository orderRepository,
        TimeProvider timeProvider,
        ILogger<CustomerDeletedIntegrationEventHandler> logger)
    {
        logger.LogInformation("Processing customer deletion for {CustomerId}",
            integrationEvent.CustomerId);

        Result<CustomerId> customerIdResult = CustomerId.FromString(integrationEvent.CustomerId);
        if (customerIdResult.IsFailure)
        {
            logger.LogWarning("Failed to parse CustomerId: {Error}", customerIdResult.Error);
            return;
        }

        IReadOnlyList<Order> customerOrders = await orderRepository.GetByCustomerIdAsync(
            customerIdResult.Value);

        if (customerOrders.Count == 0)
        {
            logger.LogInformation("No orders found for customer {CustomerId}",
                integrationEvent.CustomerId);
            return;
        }

        DateTime deletedAt = timeProvider.GetUtcNow().UtcDateTime;

        foreach (Order order in customerOrders)
        {
            order.MarkAsDeleted(deletedAt);

            await orderRepository.DeleteAsync(order.Id);
        }

        // Save changes triggers domain event publishing
        await orderRepository.SaveChangesAsync();

        logger.LogInformation("Successfully deleted {Count} orders for customer {CustomerId}",
            customerOrders.Count, integrationEvent.CustomerId);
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


