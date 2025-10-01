# Contract Layer Patterns

This file contains patterns for defining commands, queries, results, and integration events in the Contracts layer.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - Module contracts and communication

---



### Command/Query Definition

**Purpose:** Define commands and queries with required properties for API requests.

**When to Use:** All commands and queries in the Contracts project.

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

/// <summary>
/// Query to get order details by ID.
/// </summary>
public sealed record GetOrderQuery
{
    public required string OrderId { get; init; }
    public required string CustomerId { get; init; }
}

/// <summary>
/// Query to get paginated orders.
/// </summary>
public sealed record GetOrdersQuery
{
    public required string CustomerId { get; init; }
    public int? Page { get; init; }
    public int? Limit { get; init; }
    public string? Sort { get; init; }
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

### Result Type

**Purpose:** Define result DTOs returned from commands/queries.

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

/// <summary>
/// Result containing order details.
/// </summary>
public sealed record OrderDetailDto
{
    public Guid Id { get; init; }
    public Guid CustomerId { get; init; }
    public string Status { get; init; } = string.Empty;
    public OrderItemDto[] Items { get; init; } = [];
    public DateTime CreatedAt { get; init; }
    public DateTime? UpdatedAt { get; init; }
}

public sealed record OrderItemDto
{
    public Guid Id { get; init; }
    public string ProductName { get; init; } = string.Empty;
    public int Quantity { get; init; }
    public decimal Price { get; init; }
}
```

**Key Points:**
- **NO required modifier**: Breaks JSON deserialization
- **Default values for reference types**: `= string.Empty`, `= []`
- **{get; init;}**: Immutable
- **Suffix with Result or Dto**: Clear naming

---

### Integration Event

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

