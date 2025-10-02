# Validation and Error Handling Patterns

This file contains patterns for validation, error handling, and the Result pattern.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [CODING_CONVENTIONS.md](../../CODING_CONVENTIONS.md) - Error handling conventions

---

## Result Pattern

**Purpose:** Represent operation outcomes without throwing exceptions for business errors.

**When to Use:** All domain operations, command handlers, query handlers.

**Example:**

```csharp
using Base.Domain.Result;

namespace Orders.Domain;

public sealed class Order : AggregateRoot<OrderId>
{
    public Result Confirm(DateTime confirmedAt)
    {
        if (_items.Count == 0)
            return new Error("Order.NoItems", "Cannot confirm an empty order.", ErrorType.Validation);

        Status = OrderStatus.Confirmed;
        UpdatedAt = confirmedAt;

        AddDomainEvent(new OrderConfirmedEvent(Id, CustomerId, confirmedAt));

        return Result.Success();
    }

    public Result<OrderItem> AddItem(ProductId productId, int quantity, Money price, DateTime addedAt)
    {
        if (_items.Count >= MAX_ITEMS)
            return new Error("Order.MaxItemsExceeded",
                $"Cannot add more than {MAX_ITEMS} items to an order.", ErrorType.Validation);

        var item = OrderItem.Create(OrderItemId.New(), productId, quantity, price);
        _items.Add(item);

        return item;
    }
}
```

**Key Points:**
- **Result**: For operations that return no value on success
- **Result<T>**: For operations that return a value on success
- **Error codes**: Use consistent prefixes (Order.*, Customer.*)
- **ErrorType**: Validation, NotFound, Failure, etc.

---

## Value Object Validation

**Purpose:** Validate at construction time to ensure value objects are always valid.

**When to Use:** For all value objects with validation rules.

**Example:**

```csharp
using Base.Domain.Result;

namespace Orders.Domain;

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
- **Private constructor**: Force use of Create method
- **Create returns Result**: Validation can fail
- **Trim/normalize**: Clean input before validation
- **Error constants**: Nested Codes class
- **Descriptive messages**: User-friendly error messages

---

## Strongly-Typed ID Validation

**Purpose:** Validate IDs at creation time.

**Example:**

```csharp
using Base.Domain.Result;

namespace Orders.Domain;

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
}
```

**Key Points:**
- **FromGuid/FromString**: Factory methods with validation
- **Reject empty GUIDs**: Prevent 00000000-0000-0000-0000-000000000000
- **Try-catch**: Handle parse errors gracefully

---

## Error Types

**Purpose:** Categorize errors for consistent handling.

**ErrorType Enum:**

```csharp
namespace Base.Domain.Result;

public enum ErrorType
{
    Validation,    // User input errors
    NotFound,      // Resource not found
    Conflict,      // Duplicate resource
    Failure        // System/external failures
}
```

**Mapping to HTTP Status Codes (API Layer):**

```csharp
private IActionResult HandleError(Error error)
{
    return error.Type switch
    {
        ErrorType.Validation => BadRequest(new ValidationProblemDetails
        {
            Detail = error.Description,
            Type = error.Code
        }),
        ErrorType.NotFound => NotFound(new ProblemDetails
        {
            Detail = error.Description,
            Type = error.Code
        }),
        ErrorType.Conflict => Conflict(new ProblemDetails
        {
            Detail = error.Description,
            Type = error.Code
        }),
        ErrorType.Failure => StatusCode(500, new ProblemDetails
        {
            Detail = error.Description,
            Type = error.Code
        }),
        _ => StatusCode(500, new ProblemDetails
        {
            Detail = "An unexpected error occurred.",
            Type = "UnexpectedError"
        })
    };
}
```

**Key Points:**
- **Validation**: 400 Bad Request
- **NotFound**: 404 Not Found
- **Conflict**: 409 Conflict
- **Failure**: 500 Internal Server Error

---

## GetValueOrThrow Extension

**Purpose:** Unwrap Result<T> or throw exception (for scenarios where Result should always succeed).

**When to Use:** EF Core value object conversions, test builders.

**Example:**

```csharp
using Base.Domain.Result;

namespace Base.Infrastructure.Extensions;

public static class ResultExtensions
{
    public static T GetValueOrThrow<T>(this Result<T> result, string errorMessage)
    {
        if (result.IsSuccess)
            return result.Value;

        throw new InvalidOperationException(
            $"{errorMessage}. Error: {result.Error.Code} - {result.Error.Description}");
    }
}
```

**Usage:**

```csharp
// In EF Core entity configuration
builder.Property(o => o.Id)
    .HasConversion(
        id => id.Value,
        guid => OrderId.FromGuid(guid)
            .GetValueOrThrow($"Invalid OrderId in database: {guid}"));

// In test builder
public Order Build()
{
    Result<Order> result = Order.Create(_customerId, _createdAt);
    return result.GetValueOrThrow("Failed to build Order for test");
}
```

**Key Points:**
- **Database reads**: Assume valid data
- **Test builders**: Test setup errors should fail fast
- **Informative error**: Include context in error message

---

## Command Handler Validation

**Purpose:** Validate command parameters before executing business logic.

**Example:**

```csharp
public static async Task<Result<CreateOrderResult>> Handle(
    CreateOrderCommand command,
    IOrderRepository orderRepository,
    OrdersDbContext dbContext,
    TimeProvider timeProvider,
    CancellationToken cancellationToken)
{
    // Validate IDs
    Result<CustomerId> customerIdResult = CustomerId.FromString(command.CustomerId);
    if (customerIdResult.IsFailure)
        return customerIdResult.Error;

    // Validate business rules via domain
    DateTime now = timeProvider.GetUtcNow().UtcDateTime;
    Result<Order> orderResult = Order.Create(customerIdResult.Value, now);
    if (orderResult.IsFailure)
        return orderResult.Error;

    // Continue with persistence
    // ...
}
```

**Key Points:**
- **Validate early**: Check inputs before domain logic
- **Chain Results**: Return first error
- **Domain validation**: Let domain model validate business rules

---

## Query Handler Validation

**Purpose:** Validate query parameters.

**Example:**

```csharp
public static async Task<Result<GetOrdersResult>> Handle(
    GetOrdersQuery query,
    IOrdersQueryContext queryContext,
    CancellationToken cancellationToken)
{
    // Validate customer ID
    Result<CustomerId> customerIdResult = CustomerId.FromString(query.CustomerId);
    if (customerIdResult.IsFailure)
        return customerIdResult.Error;

    // Validate pagination
    Result<PagingParameters> pagingResult = PaginationHelpers.CreatePagingParameters(
        query.Page,
        query.Limit);
    if (pagingResult.IsFailure)
        return pagingResult.Error;

    // Validate sort parameter
    Result<(OrdersSortBy sortBy, bool ascending)> sortResult =
        OrdersSortParameterParser.Parse(query.Sort);
    if (sortResult.IsFailure)
        return sortResult.Error;

    // Continue with query
    // ...
}
```

---

## Testing Validation

**Purpose:** Test validation scenarios with Theory tests.

**Example:**

```csharp
[Theory]
[InlineData("")]
[InlineData("   ")]
[InlineData("invalid-email")]
[InlineData("test@")]
[InlineData("@example.com")]
public async Task PostCustomers_WithInvalidEmail_ReturnsBadRequest(string invalidEmail)
{
    // Arrange
    CreateCustomerCommand command = new CreateCustomerCommandBuilder()
        .WithEmail(invalidEmail)
        .Build();

    // Act
    HttpResponseMessage response = await HttpClient.PostAsync(
        "/api/v1/customers",
        ToJsonContent(command));

    // Assert
    Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
}

[Theory]
[InlineData(0)]
[InlineData(-1)]
[InlineData(-100)]
public void AddItem_WithInvalidQuantity_ReturnsError(int invalidQuantity)
{
    // Arrange
    var order = new OrderBuilder().Build();

    // Act
    Result<OrderItem> result = order.AddItem(
        ProductId.New(),
        invalidQuantity,
        Money.Create(10.00m, "USD").Value,
        DateTime.UtcNow);

    // Assert
    Assert.True(result.IsFailure);
    Assert.Equal("Order.InvalidQuantity", result.Error.Code);
}
```

**Key Points:**
- **Theory tests**: Test multiple validation cases
- **InlineData**: Provide invalid values
- **Assert error**: Check both IsFailure and Error.Code

---
