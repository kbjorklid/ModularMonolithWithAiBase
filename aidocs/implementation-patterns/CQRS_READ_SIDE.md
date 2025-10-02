# CQRS Read Side Patterns

This file contains patterns for implementing read operations (Queries) using CQRS, cutting through all layers from API to Infrastructure.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - CQRS architecture

---

## Overview

The read side of CQRS handles data retrieval through Queries. A complete read operation flows through:

1. **API Layer**: Controller receives HTTP request, maps to Query
2. **Contracts Layer**: Query definition and Result DTOs
3. **Application Layer**: Query handler performs read-only operations
4. **Infrastructure Layer**: Query Context provides read-only access to data

The read side bypasses the domain model for performance, projecting directly to DTOs.

---

## Query Definition (Contracts Layer)

**Purpose:** Define queries with required properties for API requests.

**When to Use:** All read operations in the Contracts project.

**Example:**

```csharp
namespace Orders.Contracts;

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
- **Nullable for optional**: int?, string? for optional parameters (pagination, sorting, filtering)

**Usage:**

```csharp
GetOrderQuery query = new()
{
    OrderId = "123",
    CustomerId = "456"
};
```

---

## Result DTOs (Contracts Layer)

**Purpose:** Define result DTOs returned from queries.

**When to Use:** All result types in the Contracts project.

**Example:**

```csharp
namespace Orders.Contracts;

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
- **Suffix with Dto or Result**: Clear naming

---

## Query Context Interface (Application Layer)

**Purpose:** Define a strict, read-only contract for query handlers, ensuring they only have access to querying capabilities and are decoupled from the write-side DbContext.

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

## QueryCriteria with Fluent Builder (Domain Layer)

**Purpose:** Encapsulate complex query parameters with validation in a type-safe, fluent API.

**When to Use:** For queries with multiple optional parameters (filtering, sorting, paging).

**Complete Example:**

```csharp
using Base.Domain;
using Base.Domain.Result;

namespace Orders.Domain;

/// <summary>
/// Represents query criteria for searching and filtering orders with validation.
/// </summary>
public readonly record struct OrderQueryCriteria
{
    public static class Codes
    {
        public const string InvalidCustomerId = "OrderQueryCriteria.InvalidCustomerId";
    }

    public PagingParameters PagingParameters { get; }
    public CustomerId? CustomerIdFilter { get; }
    public OrderStatus? StatusFilter { get; }
    public OrdersSortBy SortBy { get; }
    public bool Ascending { get; }

    private OrderQueryCriteria(
        PagingParameters pagingParameters,
        CustomerId? customerIdFilter,
        OrderStatus? statusFilter,
        OrdersSortBy sortBy,
        bool ascending)
    {
        PagingParameters = pagingParameters;
        CustomerIdFilter = customerIdFilter;
        StatusFilter = statusFilter;
        SortBy = sortBy;
        Ascending = ascending;
    }

    public static OrderQueryCriteriaBuilder Builder(PagingParameters pagingParameters)
    {
        return new OrderQueryCriteriaBuilder(pagingParameters);
    }

    /// <summary>
    /// Fluent builder for OrderQueryCriteria with method chaining.
    /// </summary>
    public class OrderQueryCriteriaBuilder
    {
        private readonly PagingParameters _pagingParameters;
        private CustomerId? _customerIdFilter;
        private OrderStatus? _statusFilter;
        private OrdersSortBy _sortBy = OrdersSortBy.CreatedAt;
        private bool _ascending = false;

        internal OrderQueryCriteriaBuilder(PagingParameters pagingParameters)
        {
            _pagingParameters = pagingParameters;
        }

        public OrderQueryCriteriaBuilder WithCustomerIdFilter(CustomerId customerId)
        {
            _customerIdFilter = customerId;
            return this;
        }

        public OrderQueryCriteriaBuilder WithStatusFilter(OrderStatus status)
        {
            _statusFilter = status;
            return this;
        }

        public OrderQueryCriteriaBuilder WithSortBy(OrdersSortBy sortBy, bool ascending = false)
        {
            _sortBy = sortBy;
            _ascending = ascending;
            return this;
        }

        public OrderQueryCriteriaBuilder Descending()
        {
            _ascending = false;
            return this;
        }

        public OrderQueryCriteriaBuilder Ascending()
        {
            _ascending = true;
            return this;
        }

        public Result<OrderQueryCriteria> Build()
        {
            return Create(_pagingParameters, _customerIdFilter, _statusFilter, _sortBy, _ascending);
        }
    }

    private static Result<OrderQueryCriteria> Create(
        PagingParameters pagingParameters,
        CustomerId? customerIdFilter,
        OrderStatus? statusFilter,
        OrdersSortBy sortBy,
        bool ascending)
    {
        // Validation logic here if needed
        return new OrderQueryCriteria(pagingParameters, customerIdFilter, statusFilter, sortBy, ascending);
    }
}
```

**Usage:**

```csharp
Result<OrderQueryCriteria> criteriaResult = OrderQueryCriteria
    .Builder(pagingParams)
    .WithCustomerIdFilter(customerId)
    .WithStatusFilter(OrderStatus.Confirmed)
    .WithSortBy(OrdersSortBy.CreatedAt)
    .Descending()
    .Build();

if (criteriaResult.IsSuccess)
{
    PagedResult<Order> orders = await repository.FindOrdersAsync(criteriaResult.Value);
}
```

**Key Points:**
- **readonly record struct**: Immutable, value semantics
- **Private constructor**: Force use of builder
- **Nested builder class**: Fluent API pattern
- **Build() returns Result**: Validation at build time
- **Optional parameters**: Use nullable types
- **Default values**: Sensible defaults in builder

---

## Query Handler (Application Layer)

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
- **IQueryContext dependency**: Read-only access to data
- **No domain model mutations**: Read-only operation
- **Direct projection to DTOs**: Bypass domain model for performance
- **QueryCriteria pattern**: Encapsulate complex query logic
- **Return Result<T>**: Consistent error handling
- **AsNoTracking**: Already applied in IQueryContext implementation

**Common Mistakes:**
- Trying to use domain logic in queries (CQRS violation)
- Not validating query parameters
- Forgetting pagination

---

## API Endpoint (API Layer)

**Purpose:** Orchestrate HTTP requests by mapping to queries and handling responses.

**When to Use:** Every REST API read endpoint (GET).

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

    [HttpGet]
    [ProducesResponseType(typeof(GetOrdersApiResponse), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(ValidationProblemDetails), StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> GetOrders(
        [FromQuery] string customerId,
        [FromQuery] int? page,
        [FromQuery] int? limit,
        [FromQuery] string? sort)
    {
        GetOrdersQuery query = new()
        {
            CustomerId = customerId,
            Page = page,
            Limit = limit,
            Sort = sort
        };

        Result<GetOrdersResult> result = await _messageBus.InvokeAsync<Result<GetOrdersResult>>(query);

        if (result.IsSuccess)
        {
            GetOrdersApiResponse response = ToApiResponse(result.Value);
            return Ok(response);
        }

        return HandleError(result.Error);
    }
}
```

**API Structures File:**

```csharp
namespace ApiHost.Orders;

// Response DTOs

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
```

**Key Points:**
- **Thin controller**: Only mapping and orchestration
- **IMessageBus dependency**: Send queries through message bus
- **ProducesResponseType**: Document responses for OpenAPI
- **[FromQuery] parameters**: For pagination, sorting, filtering
- **Separate ApiStructures file**: Better organization

---

## Sorting and Filtering

**Purpose:** Parse and validate sort parameters from query strings.

**Example:**

```csharp
using Base.Domain.Result;

namespace Orders.Application.Helpers;

public static class OrdersSortParameterParser
{
    public static Result<(OrdersSortBy sortBy, bool ascending)> Parse(string? sortParameter)
    {
        if (string.IsNullOrWhiteSpace(sortParameter))
        {
            // Default: newest first
            return (OrdersSortBy.CreatedAt, ascending: false);
        }

        bool ascending = !sortParameter.StartsWith('-');
        string fieldName = ascending ? sortParameter : sortParameter[1..];

        OrdersSortBy sortBy = fieldName.ToLowerInvariant() switch
        {
            "createdat" => OrdersSortBy.CreatedAt,
            "status" => OrdersSortBy.Status,
            _ => OrdersSortBy.CreatedAt
        };

        return (sortBy, ascending);
    }
}
```

**Usage:**
- `?sort=createdAt` - Ascending by created date
- `?sort=-createdAt` - Descending by created date (newest first)
- `?sort=status` - Ascending by status

---
