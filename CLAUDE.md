# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Environment

Even if the OS is Windows, use bash commands. That is, to remove a file, use the `rm` command as an example.
The windows commands will not work (if you must use windows-based commands, prepend them with `powershell`).

## Project Overview

This is a **.NET 9.0 Modular Monolith** template built using Domain-Driven Design, Clean Architecture, and CQRS patterns. It provides a comprehensive foundation for building scalable, maintainable backend services with clear module boundaries and architectural compliance.

## Documentation Structure

This project maintains comprehensive documentation designed for both human developers and AI agents. Read the appropriate file based on your current task:

### Core Architecture Documentation
- **[README.md](./README.md)** - Start here for project overview, business context, and typical workflows
- **[ARCHITECTURE.md](./ARCHITECTURE.md)** - Deep dive into modular monolith structure, Clean Architecture layers, CQRS implementation, and inter-module communication patterns
- **[CODING_CONVENTIONS.md](./CODING_CONVENTIONS.md)** - DDD implementations, error handling, data mapping, naming conventions, and inheritance rules
- **[REST_CONVENTIONS.md](./REST_CONVENTIONS.md)** - API design standards, versioning, URI conventions, JSON formatting, filtering, sorting, and pagination
- **[TESTING_CONVENTIONS.md](./TESTING_CONVENTIONS.md)** - Testing strategy (test diamond), project organization, system vs unit test guidelines, and Test Object Builder patterns

### Module-Specific Documentation
- **[src/{ModuleName}/DOMAIN.md](./src/{ModuleName}/DOMAIN.md)** - Domain model design for specific modules including aggregates, entities, value objects, and domain events

### Implementation Patterns (for AI Agents)
- **[aidocs/implementation-patterns/INDEX.md](./aidocs/implementation-patterns/INDEX.md)** - **START HERE** for examples of how to solve common implementation  
    level problems. The INDEX.md describes focused pattern files organized by architectural layer. Read this file if you think
    you need to access the examples. If you do not find the pattern for something in existing code, do use
    this library of examples. Examples include (but is not limited to):
  - Application startup and composition root (Program.cs, module registration)
  - System testing infrastructure (Testcontainers, WebApplicationFactory)
  - Domain layer patterns (aggregates, value objects, strongly-typed IDs)
  - Application layer patterns (command/query handlers, integration events)
  - Infrastructure layer patterns (DbContext, repositories, EF Core configurations)
  - API layer patterns (controllers, error handling)
  - Contract layer patterns (commands, queries, integration events)
  - Testing patterns (test object builders, system tests)

## Development Commands

### Building and Testing
```bash
# Build entire solution
dotnet build

# Run all tests
dotnet test

# Run specific test project
dotnet test tests/SystemTests/SystemTests.csproj
dotnet test tests/BuildingBlocks/Base.Domain.Tests/Base.Domain.Tests.csproj

# Run API locally
dotnet run --project src/ApiHost/ApiHost.csproj
```

### Module Management
```powershell
# Create new module with complete structure
.\Add-Module.ps1 -ModuleName "ModuleName"
```

### Database (Local Development)
```bash
# Start PostgreSQL database
docker-compose up -d

# Stop database
docker-compose down

# View database logs
docker-compose logs postgres

# Connect to database (adjust container name and database name as needed)
docker exec -it <container-name> psql -U postgres -d <database-name>
```

## Architecture Summary

**Modular Monolith** with each **Module** as a **Bounded Context** from DDD. **Clean Architecture** within modules with dependencies flowing inward: `Domain ← Application ← Infrastructure`. **CQRS** separates writes (Commands) from reads (Queries). Modules communicate only through `Contracts` projects via message bus.

> **For detailed architecture information, see [ARCHITECTURE.md](./ARCHITECTURE.md)**

## Key Conventions Summary

- **Naming**: Strongly typed IDs, suffix conventions for Commands/Queries/Handlers
- **Testing**: Test Diamond strategy with XUnit, NSubstitute, and Test Object Builders
- **Error Handling**: Result pattern, validation exceptions, manual mapping
- **REST**: Versioned APIs, kebab-case URIs, camelCase JSON

> **For complete conventions, see:**
> - **[CODING_CONVENTIONS.md](./CODING_CONVENTIONS.md)** - DDD, naming, error handling, mapping
> - **[TESTING_CONVENTIONS.md](./TESTING_CONVENTIONS.md)** - Test strategy, organization, practices
> - **[REST_CONVENTIONS.md](./REST_CONVENTIONS.md)** - API design standards

## Quick Reference

### Project Dependencies Flow
1. **Domain** → Base.Domain only
2. **Application** → Domain + Contracts + Base.Application + (other module Contracts)
3. **Infrastructure** → Application + Base.Infrastructure
4. **ApiHost** → All module Applications + Contracts
5. **Tests** → Corresponding source projects

### Core Principles
- Entity identifiers must be strongly typed value objects
- Value Objects validate at construction time
- Manual mapping between layers (extension methods/static methods)
- Always use Test Object Builders for test data
- Commands change state, Queries read data - never mix responsibilities
- When the 'Result' pattern is needed, use @src\BuildingBlocks\Base.Domain\Result.cs class
- When Domain objects are created, check if there is a suitable base class or interface in @src\BuildingBlocks\Base.Domain\ , and if yes, derive the class from that.
