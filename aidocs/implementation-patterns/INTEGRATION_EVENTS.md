# Integration Events Patterns

This file contains patterns for implementing integration events for cross-module communication.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - Module communication

---

## Overview

Integration events enable modules to communicate without direct dependencies. They flow through:

1. **Contracts Layer**: Integration event definition (public API)
2. **Application Layer**: Domain-to-integration event conversion
3. **Application Layer (Other Module)**: Integration event handler responds

---

## Integration Event Definition (Contracts Layer)

**Purpose:** Define events published to other modules.

**When to Use:** For cross-module event communication.

**File Organization:**
- **Location:** `{ModuleName}.Contracts/IntegrationEvents.cs`
- **Single file:** All integration events for the module

**Example:**

```csharp
using Base.Contracts;

namespace Orders.Contracts;

/// <summary>
/// Published when an order is created.
/// </summary>
public sealed record OrderCreatedIntegrationEvent(
    DateTime OccurredOn,
    string OrderId,
    string CustomerId) : IntegrationEvent(OccurredOn);

/// <summary>
/// Published when an order is confirmed.
/// </summary>
public sealed record OrderConfirmedIntegrationEvent(
    DateTime OccurredOn,
    string OrderId,
    string CustomerId,
    decimal TotalAmount) : IntegrationEvent(OccurredOn);

/// <summary>
/// Published when an order is cancelled.
/// </summary>
public sealed record OrderCancelledIntegrationEvent(
    DateTime OccurredOn,
    string OrderId,
    string CustomerId,
    string Reason) : IntegrationEvent(OccurredOn);
```

**Base Class (from Base.Contracts):**

```csharp
namespace Base.Contracts;

/// <summary>
/// Base class for integration events published across modules.
/// </summary>
public abstract record IntegrationEvent(DateTime OccurredOn);
```

**Key Points:**
- **Inherit from IntegrationEvent**: Provides OccurredOn timestamp
- **String IDs**: Cross-module doesn't need strongly-typed IDs
- **Past tense naming**: OrderCreated, not OrderCreating
- **All in one file**: IntegrationEvents.cs per module

---

## Domain-to-Integration Event Handler (Application Layer)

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

**Key Points:**
- **Single class per module**: All converters in one file
- **Static Handle methods**: Wolverine discovery pattern
- **IMessageBus.PublishAsync**: Publish integration events
- **String IDs in integration events**: Cross-module doesn't need strongly-typed IDs
- **Integration events in Contracts**: Public API of the module

---

## Integration Event Handler (Application Layer)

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

---

## Cross-Module Data Adapter (Infrastructure Layer)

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
