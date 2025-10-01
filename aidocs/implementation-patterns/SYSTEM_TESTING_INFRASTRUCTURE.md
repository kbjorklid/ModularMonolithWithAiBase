# System Testing Infrastructure

This file contains patterns for setting up comprehensive system/integration tests using Testcontainers, WebApplicationFactory, and XUnit.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [TESTING_CONVENTIONS.md](../../TESTING_CONVENTIONS.md) - Testing strategy and practices

---

## DatabaseFixture with Testcontainers

**Purpose:** Provide shared database container and WebApplicationFactory for all system tests in a test class.

**When to Use:** Base fixture for all system test classes using XUnit's IClassFixture pattern.

**Complete Example:**

```csharp
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Time.Testing;
using NSubstitute;
using Testcontainers.PostgreSql;
using ModuleA.Infrastructure;
using ModuleB.Infrastructure;
using ModuleA.Application.Ports;
using Wolverine;

namespace SystemTests;

/// <summary>
/// Shared test fixture for database container that persists across all tests in a class.
/// </summary>
public class DatabaseFixture : IAsyncLifetime
{
    private const string TestDatabaseName = "testdb";
    private static readonly DateTimeOffset TestBaseTime = new(2024, 1, 1, 12, 0, 0, TimeSpan.Zero);

    public PostgreSqlContainer DbContainer { get; private set; } = null!;
    public WebApplicationFactory<Program> WebAppFactory { get; private set; } = null!;
    public FakeTimeProvider FakeTimeProvider { get; private set; } = null!;

    public async Task InitializeAsync()
    {
        DbContainer = new PostgreSqlBuilder()
            .WithImage("postgres:16")
            .WithLogger(NullLogger.Instance)
            .WithDatabase(TestDatabaseName)
            .WithUsername("postgres")
            .WithPassword("postgres")
            .WithCleanUp(true)
            .Build();

        await DbContainer.StartAsync();

        string containerConnectionString = DbContainer.GetConnectionString();

        FakeTimeProvider = new FakeTimeProvider(TestBaseTime);

        WebAppFactory = new WebApplicationFactory<Program>()
            .WithWebHostBuilder(builder =>
            {
                builder.UseSetting("ConnectionStrings:DefaultConnection", containerConnectionString);

                builder.ConfigureServices(services =>
                {
                    services.Remove(services.Single(descriptor => descriptor.ServiceType == typeof(TimeProvider)));
                    services.AddSingleton<TimeProvider>(FakeTimeProvider);

                    services.Configure<WolverineOptions>(opts =>
                    {
                        opts.Durability.Mode = DurabilityMode.Solo;
                        opts.LocalQueue("local");
                    });

                    services.Remove(services.Single(descriptor => descriptor.ServiceType == typeof(IEmailSenderPort)));
                    services.AddSingleton<IEmailSenderPort>(_ => MockEmailSender);
                });

                builder.ConfigureLogging(logging =>
                {
                    logging.SetMinimumLevel(LogLevel.Warning);
                    logging.AddFilter("Microsoft.AspNetCore.HttpsPolicy.HttpsRedirectionMiddleware", LogLevel.Error);
                    logging.AddFilter("Microsoft.EntityFrameworkCore.Database.Command", LogLevel.Critical);
                });
            });

        using IServiceScope scope = WebAppFactory.Services.CreateScope();

        ModuleADbContext moduleADbContext = scope.ServiceProvider.GetRequiredService<ModuleADbContext>();
        ModuleBDbContext moduleBDbContext = scope.ServiceProvider.GetRequiredService<ModuleBDbContext>();

        await moduleADbContext.Database.MigrateAsync();
        await moduleBDbContext.Database.MigrateAsync();
    }

    public Task DisposeAsync()
    {
        return Task.CompletedTask;
    }

    public static IEmailSenderPort MockEmailSender { get; } = Substitute.For<IEmailSenderPort>();
}
```

**Key Points:**
- **IAsyncLifetime**: XUnit interface for async setup/teardown
- **PostgreSqlBuilder**: Configure container before starting
  - `.WithImage("postgres:16")`: Use specific PostgreSQL version
  - `.WithLogger(NullLogger.Instance)`: Suppress container logs
  - `.WithCleanUp(true)`: Auto-cleanup after tests
- **Start container first**: Before WebApplicationFactory
- **UseSetting for connection string**: Override configuration before Program.cs runs
- **Service replacement pattern**:
  - Find service descriptor with `.Single()`
  - Remove it with `services.Remove()`
  - Add replacement with `services.AddSingleton/AddScoped()`
- **FakeTimeProvider**: Deterministic time for testing (from Microsoft.Extensions.Time.Testing)
- **Wolverine Solo mode**: No distributed queues in tests
- **Database migrations**: Run all module migrations during initialization
- **Static mocks**: Shared across all tests for easy configuration

**Common Mistakes:**
- Not starting container before WebApplicationFactory
- Forgetting to migrate all module DbContexts
- Using relative connection string override (use UseSetting, not ConfigureAppConfiguration)
- Not cleaning up mocks between test classes

---

## BaseSystemTest Abstract Class

**Purpose:** Base class for all system tests providing common infrastructure.

**When to Use:** All system test classes should inherit from this.

**Complete Example:**

```csharp
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Time.Testing;
using ModuleA.Infrastructure;
using ModuleB.Infrastructure;

namespace SystemTests;

/// <summary>
/// Base class for system tests providing common test infrastructure including database setup.
/// </summary>
public abstract class BaseSystemTest : IClassFixture<DatabaseFixture>
{
    protected readonly DatabaseFixture DatabaseFixture;
    protected WebApplicationFactory<Program> WebAppFactory => DatabaseFixture.WebAppFactory;
    protected HttpClient HttpClient { get; private set; }
    protected FakeTimeProvider FakeTimeProvider => DatabaseFixture.FakeTimeProvider;

    protected BaseSystemTest(DatabaseFixture databaseFixture)
    {
        DatabaseFixture = databaseFixture;
        HttpClient = WebAppFactory.CreateClient();

        ClearDatabaseAsync().Wait();
    }

    protected async Task ClearDatabaseAsync()
    {
        using IServiceScope scope = WebAppFactory.Services.CreateScope();

        ModuleADbContext moduleADbContext = scope.ServiceProvider.GetRequiredService<ModuleADbContext>();
        ModuleBDbContext moduleBDbContext = scope.ServiceProvider.GetRequiredService<ModuleBDbContext>();

        await moduleADbContext.Database.ExecuteSqlRawAsync("TRUNCATE TABLE \"ModuleA\".\"Customers\" CASCADE");
        await moduleBDbContext.Database.ExecuteSqlRawAsync("TRUNCATE TABLE \"ModuleB\".\"Orders\" CASCADE");
    }

    protected static StringContent ToJsonContent(object obj)
    {
        string json = JsonSerializer.Serialize(obj,
            new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.CamelCase });
        return new StringContent(json, Encoding.UTF8, "application/json");
    }

    protected static async Task<T> FromJsonAsync<T>(HttpResponseMessage response)
    {
        string json = await response.Content.ReadAsStringAsync();
        return JsonSerializer.Deserialize<T>(json,
            new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.CamelCase })!;
    }
}
```

**Key Points:**
- **IClassFixture<DatabaseFixture>**: XUnit pattern for shared fixture
- **Constructor**: Creates HttpClient and clears database
- **Database clearing**: TRUNCATE with CASCADE per module schema
- **Wait() on async**: Necessary in constructor
- **ToJsonContent**: camelCase for API requests
- **FromJsonAsync**: camelCase for API responses
- **Protected properties**: Allow test access to fixture components

**Common Mistakes:**
- Forgetting to clear database in constructor
- Wrong schema/table names in TRUNCATE
- Not using CASCADE
- Using PascalCase instead of camelCase in JSON serialization

---

## SystemTests Project Configuration

**Purpose:** Configure SystemTests project with required dependencies.

**When to Use:** Every modular monolith needs a SystemTests project.

**SystemTests.csproj:**

```xml
<Project Sdk="Microsoft.NET.Sdk">

  <PropertyGroup>
    <TargetFramework>net9.0</TargetFramework>
    <ImplicitUsings>enable</ImplicitUsings>
    <Nullable>enable</Nullable>
    <IsPackable>false</IsPackable>
  </PropertyGroup>

  <ItemGroup>
    <!-- Testing framework -->
    <PackageReference Include="xunit" />
    <PackageReference Include="xunit.runner.visualstudio" />
    <PackageReference Include="Microsoft.NET.Test.Sdk" />
    <PackageReference Include="coverlet.collector" />

    <!-- ASP.NET Core testing -->
    <PackageReference Include="Microsoft.AspNetCore.Mvc.Testing" />

    <!-- Testcontainers for database -->
    <PackageReference Include="Testcontainers.PostgreSql" />

    <!-- Mocking framework -->
    <PackageReference Include="NSubstitute" />

    <!-- Fake time provider -->
    <PackageReference Include="Microsoft.Extensions.TimeProvider.Testing" />
  </ItemGroup>

  <ItemGroup>
    <!-- Global using for XUnit -->
    <Using Include="Xunit" />
  </ItemGroup>

  <ItemGroup>
    <!-- Reference ApiHost for Program class -->
    <ProjectReference Include="..\..\src\ApiHost\ApiHost.csproj" />

    <!-- Reference all module Contracts for DTOs -->
    <ProjectReference Include="..\..\src\ModuleA\ModuleA.Contracts\ModuleA.Contracts.csproj" />
    <ProjectReference Include="..\..\src\ModuleB\ModuleB.Contracts\ModuleB.Contracts.csproj" />
  </ItemGroup>

  <ItemGroup>
    <!-- Copy appsettings.json to output -->
    <Content Include="appsettings.json">
      <CopyToOutputDirectory>PreserveNewest</CopyToOutputDirectory>
    </Content>
  </ItemGroup>

</Project>
```

**appsettings.json (minimal for tests):**

```json
{
  "ConnectionStrings": {
    "DefaultConnection": "Server=localhost;Port=5432;Database=testdb;User Id=postgres;Password=postgres;"
  }
}
```

**Key Points:**
- **Testcontainers.PostgreSql**: For database container
- **Microsoft.AspNetCore.Mvc.Testing**: For WebApplicationFactory
- **Microsoft.Extensions.TimeProvider.Testing**: For FakeTimeProvider
- **NSubstitute**: Mocking framework
- **Global using for Xunit**: Adds `using Xunit;` to all test files
- **Reference ApiHost**: To access Program class
- **Reference Contracts only**: Not Infrastructure or Domain
- **appsettings.json**: Placeholder, gets overridden by DatabaseFixture

---

## Test Helper Class

**Purpose:** Provide reusable test operations for a specific module.

**When to Use:** When multiple tests need to perform the same setup operations (e.g., creating test data).

**Example:**

```csharp
using System.Text;
using System.Text.Json;
using SystemTests.TestObjectBuilders;
using Customers.Contracts;

namespace SystemTests.Customers;

/// <summary>
/// Helper class for Customers-related system test operations.
/// </summary>
public static class CustomerTestHelper
{
    public static async Task<Guid> CreateCustomerAsync(HttpClient httpClient, CreateCustomerCommand command)
    {
        HttpResponseMessage createResponse = await httpClient.PostAsync(
            "/api/v1/customers",
            ToJsonContent(command));

        CreateCustomerResult createdCustomer = await FromJsonAsync<CreateCustomerResult>(createResponse);
        return createdCustomer.CustomerId;
    }

    public static async Task<Guid> CreateCustomerAsync(HttpClient httpClient)
    {
        CreateCustomerCommand command = new CreateCustomerCommandBuilder().Build();
        return await CreateCustomerAsync(httpClient, command);
    }

    private static StringContent ToJsonContent(object obj)
    {
        string json = JsonSerializer.Serialize(obj,
            new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.CamelCase });
        return new StringContent(json, Encoding.UTF8, "application/json");
    }

    private static async Task<T> FromJsonAsync<T>(HttpResponseMessage response)
    {
        string content = await response.Content.ReadAsStringAsync();
        return JsonSerializer.Deserialize<T>(content,
            new JsonSerializerOptions { PropertyNamingPolicy = JsonNamingPolicy.CamelCase })!;
    }
}
```

**Usage:**

```csharp
Guid customerId = await CustomerTestHelper.CreateCustomerAsync(HttpClient);
```

**Key Points:**
- **Static class**: No state, only utility methods
- **Module-specific**: One helper per module
- **API-based creation**: Uses actual HTTP endpoints for data setup
- **Overloads**: Accept specific command or use defaults
- **Private helpers**: Duplicate ToJsonContent/FromJsonAsync
