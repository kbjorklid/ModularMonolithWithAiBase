# Application Startup & Composition Root

This file contains patterns for setting up the application composition root where all modules are wired together.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - Architectural concepts

---

## Program.cs Complete Setup

**Purpose:** Configure ASP.NET Core application with Wolverine message bus, multiple modules, and SQL database support.

**When to Use:** Every modular monolith needs this as the composition root where all modules are wired together.

**Complete Example:**

```csharp
using ModuleA.Application;
using ModuleA.Infrastructure;
using ModuleB.Application;
using ModuleB.Infrastructure;
using ModuleC.Infrastructure;
using Wolverine;

WebApplicationBuilder builder = WebApplication.CreateBuilder(args);

builder.Services.AddOpenApi();
builder.Services.AddSwaggerGen();
builder.Services.AddProblemDetails();
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddControllers();

string connectionString = builder.Configuration.GetConnectionString("DefaultConnection") ??
                         throw new Exception("No connection string found.");

builder.Services.AddModuleAInfrastructureServices(connectionString);
builder.Services.AddModuleBInfrastructureServices(connectionString);
builder.Services.AddModuleCInfrastructureServices(connectionString);

builder.Services.AddModuleAApplicationServices();

builder.Host.UseWolverine(opts =>
{
    opts.Discovery.IncludeAssembly(typeof(ModuleA.Application.AssemblyMarker).Assembly);
    opts.Discovery.IncludeAssembly(typeof(ModuleB.Application.AssemblyMarker).Assembly);
    opts.Discovery.IncludeAssembly(typeof(ModuleC.Application.AssemblyMarker).Assembly);

    if (builder.Environment.IsDevelopment())
    {
        opts.Durability.Mode = DurabilityMode.Solo;
    }
});

WebApplication app = builder.Build();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
    app.UseSwagger();
    app.UseSwaggerUI();
    app.UseDeveloperExceptionPage();
}

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler();
}

app.UseHttpsRedirection();
app.MapControllers();

app.Run();

public partial class Program { }
```

---

## Module ServiceCollectionExtensions

**Purpose:** Encapsulate module-specific dependency injection registration.

**When to Use:** Each module should have ServiceCollectionExtensions in both Infrastructure and Application layers.

### Infrastructure Layer ServiceCollectionExtensions

**Location:** `{ModuleName}.Infrastructure/ServiceCollectionExtensions.cs`

**Example:**

```csharp
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Orders.Application.Ports;
using Orders.Domain;

namespace Orders.Infrastructure;

/// <summary>
/// Extension methods for registering Orders Infrastructure services with dependency injection.
/// </summary>
public static class ServiceCollectionExtensions
{
    public static IServiceCollection AddOrdersInfrastructureServices(
        this IServiceCollection services,
        string connectionString)
    {
        services.AddDbContext<OrdersDbContext>(options =>
            options.UseNpgsql(connectionString));

        // Register repository for the write-side, depending on the full DbContext
        services.AddScoped<IOrderRepository, OrderRepository>();

        // Register a dedicated, read-only query context for the read-side
        services.AddScoped<IOrdersQueryContext>(provider =>
            provider.GetRequiredService<OrdersDbContext>());

        services.AddScoped<IEmailSenderPort, SendGridAdapter>();
        services.AddScoped<IPaymentPort, StripeAdapter>();

        return services;
    }
}
```

### Application Layer ServiceCollectionExtensions

**Location:** `{ModuleName}.Application/ServiceCollectionExtensions.cs`

**Example:**

```csharp
namespace Orders.Application;

/// <summary>
/// Extension methods for registering Orders Application services with dependency injection.
/// </summary>
public static class ServiceCollectionExtensions
{
    public static IServiceCollection AddOrdersApplicationServices(
        this IServiceCollection services)
    {
        // Only register non-handler services here
        // Example: Application-level domain services, validators, etc.
        // services.AddScoped<IOrderValidator, OrderValidator>();
        
        return services;
    }
}
```

---

## AssemblyMarker Pattern

**Purpose:** Provide a type reference for Wolverine to discover handlers in an assembly.

**When to Use:** Every module's Application layer needs this for Wolverine discovery.

**Example:**

```csharp
namespace Orders.Application;

/// <summary>
/// Marker class used for assembly reference in Wolverine configuration.
/// </summary>
public class AssemblyMarker { }
```

**Usage in Program.cs:**

```csharp
opts.Discovery.IncludeAssembly(typeof(Orders.Application.AssemblyMarker).Assembly);
```
