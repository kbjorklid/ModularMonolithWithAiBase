# Testing Patterns

This file contains patterns for writing unit tests, system tests, and test object builders.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [TESTING_CONVENTIONS.md](../../TESTING_CONVENTIONS.md) - Testing strategy and practices

---



### Test Object Builder

**Purpose:** Create test data with fluent API, specifying only relevant properties.

**When to Use:** For all test data creation in unit and system tests.

**Example:**

```csharp
namespace SystemTests.TestObjectBuilders;

/// <summary>
/// Test Object Builder for creating CreateOrderCommand instances in tests.
/// </summary>
public class CreateOrderCommandBuilder
{
    private static int _counter = 0;
    private string _customerId = Guid.NewGuid().ToString();
    private List<CreateOrderItemRequest> _items = new()
    {
        new CreateOrderItemRequest
        {
            ProductId = Guid.NewGuid().ToString(),
            Quantity = 1
        }
    };

    public CreateOrderCommandBuilder WithCustomerId(string customerId)
    {
        _customerId = customerId;
        return this;
    }

    public CreateOrderCommandBuilder WithItems(params CreateOrderItemRequest[] items)
    {
        _items = items.ToList();
        return this;
    }

    public CreateOrderCommandBuilder WithItem(string productId, int quantity)
    {
        _items.Add(new CreateOrderItemRequest
        {
            ProductId = productId,
            Quantity = quantity
        });
        return this;
    }

    public CreateOrderCommand Build()
    {
        return new CreateOrderCommand
        {
            CustomerId = _customerId,
            Items = _items.ToArray()
        };
    }
}
```

**Domain Builder Example:**

```csharp
namespace Orders.Domain.Tests.TestObjectBuilders;

/// <summary>
/// Test Object Builder for creating Order aggregates in unit tests.
/// </summary>
public class OrderBuilder
{
    private CustomerId _customerId = CustomerId.New();
    private DateTime _createdAt = DateTime.UtcNow;

    public OrderBuilder WithCustomerId(CustomerId customerId)
    {
        _customerId = customerId;
        return this;
    }

    public OrderBuilder WithCreatedAt(DateTime createdAt)
    {
        _createdAt = createdAt;
        return this;
    }

    public Order Build()
    {
        Result<Order> result = Order.Create(_customerId, _createdAt);
        if (result.IsFailure)
            throw new InvalidOperationException($"Failed to build Order: {result.Error.Description}");
        return result.Value;
    }
}
```

**Usage:**

```csharp
// Only specify what's relevant to the test
var order = new OrderBuilder()
    .WithCustomerId(customerId)  // Only this matters for this test
    .Build();

// Default values for everything else
var order2 = new OrderBuilder().Build();
```

**Key Points:**
- **Fluent API**: Return `this` from WithXxx methods
- **Defaults**: Provide sensible defaults for all properties
- **Only specify what matters**: "Assert only what you arrange"
- **Build() throws**: If domain validation fails (test setup error)
- **Counter for uniqueness**: Static counter for unique test data

---

### System Test Example

**Purpose:** Test complete system through REST API endpoints.

**When to Use:** Primary testing strategy for all features.

**Example:**

```csharp
using System.Net;
using SystemTests.TestObjectBuilders;
using Orders.Contracts;

namespace SystemTests.Orders;

/// <summary>
/// System tests for Orders POST endpoints.
/// </summary>
public class OrderControllerPostTests : BaseSystemTest
{
    public OrderControllerPostTests(DatabaseFixture databaseFixture) : base(databaseFixture)
    {
    }

    [Fact]
    public async Task PostOrders_WithValidData_ReturnsCreatedWithOrderId()
    {
        // Arrange
        Guid customerId = await CustomerTestHelper.CreateCustomerAsync(HttpClient);

        CreateOrderCommand command = new CreateOrderCommandBuilder()
            .WithCustomerId(customerId.ToString())
            .Build();

        // Act
        HttpResponseMessage response = await HttpClient.PostAsync(
            "/api/v1/orders",
            ToJsonContent(command));

        // Assert
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);

        CreateOrderResult result = await FromJsonAsync<CreateOrderResult>(response);
        Assert.NotEqual(Guid.Empty, result.OrderId);
        Assert.Equal(customerId, result.CustomerId);
        Assert.Equal("Pending", result.Status);
        Assert.Equal(FakeTimeProvider.GetUtcNow().UtcDateTime, result.CreatedAt);

        Assert.NotNull(response.Headers.Location);
        Assert.Contains(result.OrderId.ToString(), response.Headers.Location.ToString());
    }

    [Fact]
    public async Task PostOrders_WithNonexistentCustomer_ReturnsNotFound()
    {
        // Arrange
        CreateOrderCommand command = new CreateOrderCommandBuilder()
            .WithCustomerId(Guid.NewGuid().ToString())
            .Build();

        // Act
        HttpResponseMessage response = await HttpClient.PostAsync(
            "/api/v1/orders",
            ToJsonContent(command));

        // Assert
        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }
}
```

**Key Points:**
- **Inherit from BaseSystemTest**: Gets HttpClient, database clearing
- **Constructor with DatabaseFixture**: XUnit pattern
- **Arrange/Act/Assert comments**: Clear test structure
- **Test helpers for setup**: Use CustomerTestHelper, etc.
- **Test Object Builders**: For command creation
- **FakeTimeProvider**: For deterministic time assertions

---

### Theory Test for Validation

**Purpose:** Test multiple validation scenarios with a single test method.

**When to Use:** When testing validation with 3+ similar test cases.

**Example:**

```csharp
[Theory]
[InlineData("")]
[InlineData("   ")]
[InlineData("\t\t")]
[InlineData("invalid-email")]
[InlineData("test@")]
[InlineData("@example.com")]
[InlineData("test@@example.com")]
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
public async Task AddOrderItem_WithInvalidQuantity_ReturnsBadRequest(int invalidQuantity)
{
    // Arrange
    Guid orderId = await OrderTestHelper.CreateOrderAsync(HttpClient);

    AddOrderItemRequest request = new AddOrderItemRequestBuilder()
        .WithQuantity(invalidQuantity)
        .Build();

    // Act
    HttpResponseMessage response = await HttpClient.PostAsync(
        $"/api/v1/orders/{orderId}/items",
        ToJsonContent(request));

    // Assert
    Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
}
```

**Key Points:**
- **[Theory]**: XUnit attribute for parameterized tests
- **[InlineData]**: Provide test cases
- **Single assertion**: Same assertion for all cases
- **Clear test data**: Self-documenting invalid values

---

