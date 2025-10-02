# Domain Events Patterns

This file contains patterns for implementing domain events, from definition to publishing.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - Event-driven architecture

---

## Overview

Domain events represent something significant that happened in the domain. They flow through:

1. **Domain Layer**: Event definition and raising from aggregates
2. **Infrastructure Layer**: DbContext collects and publishes events
3. **Application Layer**: Domain event handlers respond to events

---

## Domain Event Definition (Domain Layer)

**Purpose:** Represent something significant that happened in the domain.

**When to Use:** When state changes in aggregates that other parts of the system care about.

**Example:**

```csharp
using Base.Domain;

namespace Orders.Domain;

/// <summary>
/// Domain event published when an order is confirmed.
/// </summary>
public sealed record OrderConfirmedEvent(
    OrderId OrderId,
    CustomerId CustomerId,
    DateTime OccurredOn) : IDomainEvent;
```

**Key Points:**
- **Immutable record**: Domain events are facts, can't change
- **Implement IDomainEvent**: Required for Wolverine discovery
- **Past tense naming**: "OrderConfirmed" not "OrderConfirming"
- **DateTime OccurredOn**: When it happened
- **Aggregate data**: Include IDs and relevant data

**Common Mistakes:**
- Using present tense (ConfirmingOrder)
- Making events mutable
- Including too much data (just IDs and key facts)

---

## Raising Domain Events from Aggregates (Domain Layer)

**Purpose:** Publish domain events when aggregate state changes successfully.

**When to Use:** In aggregate business methods after successful state change.

**Example:**

```csharp
using Base.Domain;
using Base.Domain.Result;

namespace Orders.Domain;

public sealed class Order : AggregateRoot<OrderId>
{
    // ... properties and fields

    public static Result<Order> Create(CustomerId customerId, DateTime createdAt)
    {
        var orderId = OrderId.New();
        var order = new Order(orderId, customerId, createdAt);

        // Raise domain event AFTER successful creation
        order.AddDomainEvent(new OrderCreatedEvent(orderId, customerId, createdAt));

        return order;
    }

    public Result Confirm(DateTime confirmedAt)
    {
        if (_items.Count == 0)
            return new Error("Order.NoItems", "Cannot confirm an empty order.", ErrorType.Validation);

        Status = OrderStatus.Confirmed;
        UpdatedAt = confirmedAt;

        // Raise domain event AFTER successful state change
        AddDomainEvent(new OrderConfirmedEvent(Id, CustomerId, confirmedAt));

        return Result.Success();
    }

    public Result<OrderItem> AddItem(ProductId productId, int quantity, Money price, DateTime addedAt)
    {
        // ... validation logic

        var item = OrderItem.Create(OrderItemId.New(), productId, quantity, price);
        _items.Add(item);
        UpdatedAt = addedAt;

        // Raise domain event AFTER successful state change
        AddDomainEvent(new ItemAddedEvent(Id, item.Id, productId, quantity, addedAt));

        return item;
    }
}
```

**Key Points:**
- **AddDomainEvent**: Inherited from AggregateRoot<TId>
- **After state change**: Only raise event if operation succeeds
- **Before return**: Event collection happens in-memory
- **Multiple events**: Can raise multiple events per operation

**Common Mistakes:**
- Raising event before validation
- Not raising events for state changes
- Forgetting to publish events in DbContext

---

## DbContext Event Publishing (Infrastructure Layer)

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

**Common Mistakes:**
- Publishing events before save (transaction rollback leaves orphan events)
- Not clearing events after publish
- Making IMessageBus required (breaks migrations)

---

## Domain Event Handler (Application Layer)

**Purpose:** React to domain events within the same module.

**When to Use:** When domain events require application-level logic or side effects.

**Example:**

```csharp
using Microsoft.Extensions.Logging;
using Orders.Application.Ports;
using Orders.Domain;

namespace Orders.Application;

/// <summary>
/// Handles OrderConfirmedEvent to send confirmation email.
/// </summary>
public static class OrderConfirmedEventHandler
{
    public static async Task Handle(
        OrderConfirmedEvent domainEvent,
        IEmailSenderPort emailSender,
        ILogger<OrderConfirmedEventHandler> logger,
        CancellationToken cancellationToken)
    {
        logger.LogInformation("Handling OrderConfirmedEvent for Order {OrderId}", domainEvent.OrderId);

        // Perform application-level logic (send email, update read model, etc.)
        await emailSender.SendOrderConfirmationAsync(
            domainEvent.CustomerId.ToString(),
            domainEvent.OrderId.ToString(),
            cancellationToken);

        logger.LogInformation("Order confirmation email sent for Order {OrderId}", domainEvent.OrderId);
    }
}
```

**Key Points:**
- **Static class and method**: Wolverine convention
- **Domain event first parameter**: Required for discovery
- **Inject dependencies**: Email sender, logger, etc.
- **Async/await**: For I/O operations
- **Error handling**: Let Wolverine handle retries

---
