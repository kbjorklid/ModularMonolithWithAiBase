# Repository Pattern

This file contains patterns for implementing repositories for aggregate persistence.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - Ports and adapters

---

## Repository Interface (Application Layer)

**Purpose:** Define the contract for aggregate persistence.

**When to Use:** Every aggregate root needs a repository interface.

**Example:**

```csharp
using Base.Domain;
using Orders.Domain;

namespace Orders.Application.Ports;

/// <summary>
/// Repository interface for Order aggregate persistence.
/// </summary>
public interface IOrderRepository
{
    Task<Order?> GetByIdAsync(OrderId id, CancellationToken cancellationToken = default);
    Task AddAsync(Order order, CancellationToken cancellationToken = default);
    Task UpdateAsync(Order order, CancellationToken cancellationToken = default);
    Task DeleteAsync(OrderId id, CancellationToken cancellationToken = default);
    Task<bool> ExistsAsync(OrderId id, CancellationToken cancellationToken = default);
}
```

**Key Points:**
- **Location**: Application/Ports folder (or similar)
- **Aggregate-focused**: Methods work with aggregate roots only
- **Strongly-typed IDs**: Use OrderId, not Guid or string
- **Async methods**: All operations are async
- **CancellationToken**: Support cancellation

**Common Methods:**
- **GetByIdAsync**: Load aggregate by ID
- **AddAsync**: Add new aggregate
- **UpdateAsync**: Mark aggregate as modified
- **DeleteAsync**: Remove aggregate
- **ExistsAsync**: Check if aggregate exists

---

## Repository Implementation (Infrastructure Layer)

**Purpose:** Implement repository interface for aggregate persistence and querying.

**When to Use:** Every aggregate root needs a repository implementation.

**Example:**

```csharp
using Base.Domain;
using Microsoft.EntityFrameworkCore;
using Orders.Domain;

namespace Orders.Infrastructure;

/// <summary>
/// Entity Framework implementation of the IOrderRepository.
/// </summary>
internal sealed class OrderRepository : IOrderRepository
{
    private readonly OrdersDbContext _context;

    public OrderRepository(OrdersDbContext context)
    {
        _context = context;
    }

    public async Task<Order?> GetByIdAsync(OrderId id, CancellationToken cancellationToken = default)
    {
        return await _context.Orders
            .Include(o => o.Items)  // Eager load owned entities
            .FirstOrDefaultAsync(o => o.Id == id, cancellationToken);
    }

    public async Task AddAsync(Order order, CancellationToken cancellationToken = default)
    {
        await _context.Orders.AddAsync(order, cancellationToken);
    }

    public Task UpdateAsync(Order order, CancellationToken cancellationToken = default)
    {
        _context.Orders.Update(order);
        return Task.CompletedTask;
    }

    public async Task DeleteAsync(OrderId id, CancellationToken cancellationToken = default)
    {
        Order? order = await _context.Orders.FindAsync(new object[] { id }, cancellationToken);
        if (order != null)
        {
            _context.Orders.Remove(order);
        }
    }

    public async Task<bool> ExistsAsync(OrderId id, CancellationToken cancellationToken = default)
    {
        return await _context.Orders.AnyAsync(o => o.Id == id, cancellationToken);
    }
}
```

**Key Points:**
- **internal sealed**: Repository implementations should not be public
- **Include() for navigation properties**: Eager load owned entities
- **No SaveChangesAsync**: Delegates to DbContext (triggers event publishing)
- **FindAsync for delete**: Efficient lookup by primary key

**Common Mistakes:**
- Calling SaveChangesAsync in repository (should be in handler)
- Not eager loading owned entities
- Making repository public
- Forgetting to check for null in DeleteAsync

---

## Repository with Complex Queries

**Purpose:** Support complex queries using QueryCriteria pattern.

**Interface:**

```csharp
public interface IOrderRepository
{
    // ... basic methods

    Task<PagedResult<Order>> FindOrdersAsync(
        OrderQueryCriteria criteria,
        CancellationToken cancellationToken = default);
}
```

**Implementation:**

```csharp
public async Task<PagedResult<Order>> FindOrdersAsync(
    OrderQueryCriteria criteria,
    CancellationToken cancellationToken = default)
{
    IQueryable<Order> query = _context.Orders.Include(o => o.Items);

    // Apply filters
    if (criteria.CustomerIdFilter.HasValue)
        query = query.Where(o => o.CustomerId == criteria.CustomerIdFilter.Value);

    if (criteria.StatusFilter.HasValue)
        query = query.Where(o => o.Status == criteria.StatusFilter.Value);

    // Apply sorting
    query = criteria.SortBy switch
    {
        OrdersSortBy.CreatedAt => criteria.Ascending
            ? query.OrderBy(o => o.CreatedAt)
            : query.OrderByDescending(o => o.CreatedAt),
        OrdersSortBy.Status => criteria.Ascending
            ? query.OrderBy(o => o.Status)
            : query.OrderByDescending(o => o.Status),
        _ => query.OrderByDescending(o => o.CreatedAt)
    };

    // Get total count
    int totalCount = await query.CountAsync(cancellationToken);

    // Apply pagination
    List<Order> orders = await query
        .Skip(criteria.PagingParameters.Skip)
        .Take(criteria.PagingParameters.Limit)
        .ToListAsync(cancellationToken);

    return PagedResult<Order>.Create(orders, totalCount, criteria.PagingParameters);
}
```

**Key Points:**
- **QueryCriteria**: Encapsulate all query parameters
- **Fluent query building**: Build IQueryable step by step
- **Count before pagination**: Get total for paging info
- **PagedResult**: Standard pagination response

---

## Repository Registration (Infrastructure Layer)

**Purpose:** Register repository in dependency injection container.

**Location:** `{ModuleName}.Infrastructure/ServiceCollectionExtensions.cs`

**Example:**

```csharp
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Orders.Application.Ports;
using Orders.Infrastructure;

namespace Orders.Infrastructure;

public static class ServiceCollectionExtensions
{
    public static IServiceCollection AddOrdersInfrastructureServices(
        this IServiceCollection services,
        string connectionString)
    {
        services.AddDbContext<OrdersDbContext>(options =>
            options.UseNpgsql(connectionString));

        // Register repositories
        services.AddScoped<IOrderRepository, OrderRepository>();

        // Register query context
        services.AddScoped<IOrdersQueryContext>(provider =>
            provider.GetRequiredService<OrdersDbContext>());

        return services;
    }
}
```

**Key Points:**
- **Scoped lifetime**: Same lifetime as DbContext
- **Interface to implementation**: IOrderRepository → OrderRepository
- **Query context**: Separate registration for read-side

---

## Common Repository Patterns

### Find by Unique Field

```csharp
public async Task<Order?> FindByOrderNumberAsync(
    string orderNumber,
    CancellationToken cancellationToken = default)
{
    return await _context.Orders
        .Include(o => o.Items)
        .FirstOrDefaultAsync(o => o.OrderNumber == orderNumber, cancellationToken);
}
```

### Get Multiple by IDs

```csharp
public async Task<List<Order>> GetByIdsAsync(
    IEnumerable<OrderId> ids,
    CancellationToken cancellationToken = default)
{
    return await _context.Orders
        .Include(o => o.Items)
        .Where(o => ids.Contains(o.Id))
        .ToListAsync(cancellationToken);
}
```

### Count with Filter

```csharp
public async Task<int> CountByCustomerAsync(
    CustomerId customerId,
    CancellationToken cancellationToken = default)
{
    return await _context.Orders
        .CountAsync(o => o.CustomerId == customerId, cancellationToken);
}
```

---

## What NOT to Put in Repository

**❌ Don't:**
- Business logic (belongs in domain)
- Cross-aggregate queries (use query handlers)
- DTOs (repositories work with aggregates)
- SaveChangesAsync calls (delegate to DbContext)

**✓ Do:**
- Load aggregates with all owned entities
- Simple existence checks
- Aggregate-scoped queries
- Mark entities for tracking (Add/Update/Remove)

---
