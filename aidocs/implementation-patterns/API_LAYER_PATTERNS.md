# API Layer Patterns

This file contains patterns for implementing REST API controllers and API request/response structures.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [REST_CONVENTIONS.md](../../REST_CONVENTIONS.md) - API design standards

---

### Thin Controller

**Purpose:** Orchestrate HTTP requests by mapping to commands/queries and handling responses.

**When to Use:** Every REST API endpoint.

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

    [HttpGet("{id}")]
    [ProducesResponseType(typeof(OrderDetailApiResponse), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status404NotFound)]
    public async Task<IActionResult> GetOrder(string id, [FromQuery] string customerId)
    {
        GetOrderQuery query = new()
        {
            OrderId = id,
            CustomerId = customerId
        };

        Result<OrderDetailDto> result = await _messageBus.InvokeAsync<Result<OrderDetailDto>>(query);

        if (result.IsSuccess)
        {
            OrderDetailApiResponse response = ToApiResponse(result.Value);
            return Ok(response);
        }

        return HandleError(result.Error);
    }

```

---

### API Structures File

**Purpose:** Separate API DTOs from controller logic for better organization.

**When to Use:** Every controller should have a companion ApiStructures file.

**File Organization:**
- **Pattern:** `{Controller}ApiStructures.cs`
- **Example:** `OrderController.cs` → `OrderApiStructures.cs`

**Example:**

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

/// <summary>
/// API request model for updating an order.
/// </summary>
public sealed record UpdateOrderApiRequest(
    string? Status);

// Response DTOs

/// <summary>
/// API response model for creating an order.
/// </summary>
public sealed record CreateOrderApiResponse(
    string Id,
    string CustomerId,
    string Status,
    DateTime CreatedAt);

/// <summary>
/// API response model for order detail.
/// </summary>
public sealed record OrderDetailApiResponse(
    string Id,
    string CustomerId,
    string Status,
    OrderItemApiDto[] Items,
    DateTime CreatedAt,
    DateTime? UpdatedAt);

/// <summary>
/// API response model for order item detail.
/// </summary>
public sealed record OrderItemApiDto(
    string Id,
    string ProductName,
    int Quantity,
    decimal Price);

/// <summary>
/// API response model for paginated orders.
/// </summary>
public sealed record GetOrdersApiResponse(
    IReadOnlyList<OrderSummaryApiDto> Data,
    PaginationApiInfo Pagination);

//...
```



