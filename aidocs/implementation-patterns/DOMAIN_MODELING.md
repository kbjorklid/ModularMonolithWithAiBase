# Domain Modeling Patterns

This file contains patterns for implementing domain models using Domain-Driven Design (DDD) principles.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [CODING_CONVENTIONS.md](../../CODING_CONVENTIONS.md) - DDD patterns and naming conventions

---

## Strongly-Typed ID (Guid-based)

**Purpose:** Wrap primitive Guid in a type-safe value object to prevent primitive obsession.

**When to Use:** All entity identifiers should be strongly typed.

**Complete Example:**

```csharp
using Base.Domain.Result;

namespace Orders.Domain;

/// <summary>
/// Strongly typed identifier for Order entities that wraps a Guid to provide type safety.
/// </summary>
public readonly record struct OrderId(Guid Value)
{
    public static class Codes
    {
        public const string Empty = "OrderId.Empty";
        public const string GuidFormat = "OrderId.BadGuidFormat";
    }

    public static OrderId New() => new(Guid.NewGuid());

    public static Result<OrderId> FromGuid(Guid value)
    {
        return (value == Guid.Empty)
            ? new Error(Codes.Empty, "OrderId cannot be empty.", ErrorType.Validation)
            : new OrderId(value);
    }

    public static Result<OrderId> FromString(string value)
    {
        try
        {
            return FromGuid(Guid.Parse(value));
        }
        catch (FormatException)
        {
            return new Error(Codes.GuidFormat, $"Invalid Guid format: {value}.", ErrorType.Validation);
        }
    }


    public static implicit operator Guid(OrderId orderId) => orderId.Value;
    public override string ToString() => Value.ToString();
}
```

**Key Points:**
- **readonly record struct**: Immutable, value semantics, good performance
- **Nested Codes class**: Constants for error codes
- **New() method**: Only for unique identifiers (not for foreign key references)
- **FromGuid/FromString**: Factory methods with Result pattern
- **Implicit operator to Guid**: Enables seamless database operations
- **ToString override**: For logging and debugging

**Common Mistakes:**
- Using `class` instead of `record struct` (unnecessary allocations)
- Forgetting implicit operator (makes DB conversions painful)
- Including New() for non-unique identifiers

---

## Value Object with Validation

**Purpose:** Encapsulate domain concept with validation rules that cannot be violated.

**When to Use:** For domain concepts that have validation rules (email, price, quantity, etc.).

**Example:**

```csharp
using Base.Domain.Result;

namespace Orders.Domain;

/// <summary>
/// Value object representing an email address with validation.
/// </summary>
public readonly record struct Email(string Value)
{
    public static class Codes
    {
        public const string Empty = "Email.Empty";
        public const string InvalidFormat = "Email.InvalidFormat";
        public const string TooLong = "Email.TooLong";
    }

    public const int MaxLength = 320;

    public static Result<Email> Create(string value)
    {
        if (string.IsNullOrWhiteSpace(value))
            return new Error(Codes.Empty, "Email address cannot be empty.", ErrorType.Validation);

        string trimmedValue = value.Trim();

        if (trimmedValue.Length > MaxLength)
            return new Error(Codes.TooLong, $"Email cannot be longer than {MaxLength} characters.", ErrorType.Validation);

        // Use .NET's MailAddress for validation
        try
        {
            _ = new System.Net.Mail.MailAddress(trimmedValue);
        }
        catch
        {
            return new Error(Codes.InvalidFormat, "Invalid email format.", ErrorType.Validation);
        }

        return new Email(trimmedValue);
    }

    public static implicit operator string(Email email) => email.Value;

    public override string ToString() => Value;
}
```

**Key Points:**
- **readonly record struct**: Immutable value semantics
- **Private constructor**: Force use of Create method
- **Create method**: Returns Result<T> for validation
- **Validation constants**: MaxLength, Codes for errors
- **Implicit operator**: Convert to string for persistence
- **Trim on input**: Normalize data

**Common Mistakes:**
- Making constructor public (bypasses validation)
- Not trimming/normalizing input
- Forgetting implicit operator

---

## Aggregate Root

**Purpose:** Root entity of an aggregate boundary that maintains consistency and publishes domain events.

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
    /// Removes an item from the order.
    /// </summary>
    public Result RemoveItem(OrderItemId itemId, DateTime removedAt)
    {
        OrderItem? item = FindItem(itemId);
        if (item == null)
            return new Error(Codes.ItemNotFound, "Item not found in order.", ErrorType.NotFound);

        _items.Remove(item);
        UpdatedAt = removedAt;

        AddDomainEvent(new ItemRemovedEvent(Id, itemId, removedAt));

        return Result.Success();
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

## Entity (Non-Aggregate Root)

**Purpose:** Entity owned by an aggregate root that has identity but is not independently accessed.

**When to Use:** For entities within an aggregate boundary (e.g., OrderItem in Order).

**Example:**

```csharp
using Base.Domain;

namespace Orders.Domain;

/// <summary>
/// Order item entity representing a single product in an order.
/// </summary>
public sealed class OrderItem : Entity<OrderItemId>
{
    public ProductId ProductId { get; private set; }
    public int Quantity { get; private set; }
    public Money Price { get; private set; }
    public DateTime AddedAt { get; private set; }

    private OrderItem(OrderItemId id, ProductId productId, int quantity, Money price, DateTime addedAt)
        : base(id)
    {
        ProductId = productId;
        Quantity = quantity;
        Price = price;
        AddedAt = addedAt;
    }

    internal static OrderItem Create(OrderItemId id, ProductId productId, int quantity, Money price)
    {
        return new OrderItem(id, productId, quantity, price, DateTime.UtcNow);
    }

    /// <summary>
    /// Updates the quantity of this item.
    /// </summary>
    internal void UpdateQuantity(int newQuantity)
    {
        Quantity = newQuantity;
    }
}
```

**Key Points:**
- **Inherit from Entity<TId>**: Provides ID-based equality
- **internal factory**: Only aggregate root should create/modify
- **No domain events**: Events published by aggregate root
- **Private constructor**: Force use of factory
- **Simple mutations**: Business logic lives in aggregate root

---
