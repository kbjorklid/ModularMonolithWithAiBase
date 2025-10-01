# Cross-Cutting Patterns

This file contains utility patterns and extension methods that are used across multiple layers.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [CODING_CONVENTIONS.md](../../CODING_CONVENTIONS.md) - Result pattern and error handling

---



### Result Pattern Extension Methods

**Purpose:** Unwrap Result<T> or throw exception (for scenarios where Result should always succeed).

**When to Use:** EF Core value object conversions, test builders.

**Example:**

```csharp
using Base.Domain.Result;

namespace Base.Infrastructure.Extensions;

/// <summary>
/// Extension methods for working with Result types.
/// </summary>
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
