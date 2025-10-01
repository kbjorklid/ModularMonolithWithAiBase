# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Environment

Even if the OS is Windows, use bash commands. That is, to remove a file, use the `rm` command as an example.
The windows commands will not work (if you must use windows-based commands, prepend them with `powershell`).

## Project Overview

This is a **.NET 9.0 Modular Monolith** template built using Domain-Driven Design, Clean Architecture, and CQRS patterns. It provides a comprehensive foundation for building scalable, maintainable backend services with clear module boundaries and architectural compliance.

## Further Reading

Comprehensive documentation is available for specific tasks:

- **[aidocs/implementation-patterns/INDEX.md](./aidocs/implementation-patterns/INDEX.md)** - Read for concrete examples for how to implement various patterns.  

- **[aidocs/ARCHITECTURE.md](./aidocs/ARCHITECTURE.md)** - Read when understanding module boundaries, layer dependencies, CQRS implementation, or inter-module communication

- **[aidocs/CODING_CONVENTIONS.md](./aidocs/CODING_CONVENTIONS.md)** - Read when implementing domain models, handling errors, mapping data between layers, or choosing naming conventions

- **[aidocs/REST_CONVENTIONS.md](./aidocs/REST_CONVENTIONS.md)** - Read when designing API endpoints, implementing versioning, formatting responses, or adding filtering/sorting/pagination

- **[aidocs/TESTING_CONVENTIONS.md](./aidocs/TESTING_CONVENTIONS.md)** - Read when writing tests, choosing between system vs unit tests, or creating test data builders

- **[src/{ModuleName}/DOMAIN.md](./src/{ModuleName}/DOMAIN.md)** - Read when working within a specific module to understand its domain model, aggregates, and business rules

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

### Project and Module Management
```powershell
# Bootstrap a new modular monolith project from this template
.\Create-ModularMonolith.ps1

# Add a new module to existing project with complete structure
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

> **For detailed architecture information, see [ARCHITECTURE.md](./aidocs/ARCHITECTURE.md)**

## Key Conventions Summary

- **Naming**: Strongly typed IDs, suffix conventions for Commands/Queries/Handlers
- **Testing**: Test Diamond strategy with XUnit, NSubstitute, and Test Object Builders
- **Error Handling**: Result pattern, validation exceptions, manual mapping
- **REST**: Versioned APIs, kebab-case URIs, camelCase JSON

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
