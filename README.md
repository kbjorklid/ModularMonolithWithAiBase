# Modular Monolith Template

A comprehensive .NET template for building scalable, maintainable backend services using Modular Monolith architecture with Domain-Driven Design, Clean Architecture, and CQRS patterns.

## Overview

This template provides a complete foundation for creating modular monolith applications with:

- **Clear module boundaries** with each module as a bounded context from DDD
- **Clean Architecture** within modules ensuring proper dependency flow
- **CQRS pattern** separating commands and queries
- **Well-defined contracts** for inter-module communication
- **Comprehensive test infrastructure** with system and unit tests
- **AI-assisted development** with detailed documentation for Claude Code

## Getting Started

### Prerequisites

- .NET 9.0 SDK or later
- PowerShell (for bootstrapping scripts)
- Docker (optional, for local database)

### Creating a New Project

1. **Clone or download this template repository**

2. **Run the bootstrapping script** to create your new modular monolith:

   ```powershell
   .\Create-ModularMonolith.ps1 -SolutionName "YourProjectName" -DotNetVersion "net9.0"
   ```

   This creates:
   - A new solution file
   - BuildingBlocks projects (Base.Domain, Base.Application, Base.Infrastructure, Base.Contracts)
   - ApiHost project
   - Test projects (Base.Domain.Tests, Base.Application.Tests, SystemTests)

3. **Add your first business module**:

   ```powershell
   .\Add-Module.ps1 -ModuleName "YourModuleName"
   ```

   This creates a complete module structure with Domain, Application, Infrastructure, and Contracts projects, plus corresponding test projects.

### Working with the Database

Start a local PostgreSQL database using Docker:

```bash
docker-compose up -d
```

Stop the database:

```bash
docker-compose down
```

## Architecture

This template follows a **Modular Monolith** architecture where:

- Each **module** represents a **bounded context** from Domain-Driven Design
- **Clean Architecture** ensures dependencies flow inward: `Domain ← Application ← Infrastructure`
- **CQRS** separates writes (Commands) from reads (Queries)
- Modules communicate **only through Contracts** projects via message bus

For detailed architecture information, see [aidocs/ARCHITECTURE.md](./aidocs/ARCHITECTURE.md)

## Documentation

Comprehensive documentation is available in the `aidocs/` directory:

- **[ARCHITECTURE.md](./aidocs/ARCHITECTURE.md)** - Module boundaries, layer dependencies, CQRS, inter-module communication
- **[CODING_CONVENTIONS.md](./aidocs/CODING_CONVENTIONS.md)** - Domain models, error handling, mapping, naming conventions
- **[REST_CONVENTIONS.md](./aidocs/REST_CONVENTIONS.md)** - API endpoints, versioning, response formatting, filtering/sorting/pagination
- **[TESTING_CONVENTIONS.md](./aidocs/TESTING_CONVENTIONS.md)** - Testing strategies, test types, test data builders
- **[implementation-patterns/](./aidocs/implementation-patterns/)** - Concrete examples for implementing various patterns

For AI-assisted development with Claude Code, see [CLAUDE.md](./CLAUDE.md)

## Key Features

### BuildingBlocks

- **Base.Domain** - Core domain abstractions (Entity, AggregateRoot, Value Objects, Result pattern, Domain Events)
- **Base.Application** - Application layer abstractions (placeholder for future shared application logic)
- **Base.Infrastructure** - Infrastructure abstractions (placeholder for future shared infrastructure)
- **Base.Contracts** - Shared contract definitions (placeholder for cross-cutting concerns)

### Module Structure

Each module follows Clean Architecture with:

```
ModuleName/
├── ModuleName.Domain/         # Domain entities, value objects, domain events
├── ModuleName.Application/    # Commands, queries, handlers, DTOs
├── ModuleName.Infrastructure/ # Persistence, external services
└── ModuleName.Contracts/      # Public contracts for other modules
```

### Testing

- **System Tests** - End-to-end API testing
- **Unit Tests** - Domain and application logic testing
- **Test Object Builders** - Fluent builders for test data

## Development Commands

```bash
# Build the solution
dotnet build

# Run all tests
dotnet test

# Run the API
dotnet run --project src/ApiHost/ApiHost.csproj
```

## Core Principles

- Entity identifiers must be strongly typed value objects
- Value Objects validate at construction time
- Manual mapping between layers (extension methods/static methods)
- Always use Test Object Builders for test data
- Commands change state, Queries read data - never mix responsibilities
- Use the Result pattern for operation outcomes

## Next Steps

1. Review the documentation in `aidocs/`
2. Create your first module using `Add-Module.ps1`
3. Implement your domain model following the patterns in Base.Domain
4. Add commands and queries in the Application layer
5. Set up persistence in the Infrastructure layer
6. Expose your API through ApiHost

## License

This template is provided as-is for creating modular monolith applications.
