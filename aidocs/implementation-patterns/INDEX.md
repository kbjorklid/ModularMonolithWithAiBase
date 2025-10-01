# Implementation Patterns Index

This directory contains detailed implementation patterns for building a .NET Modular Monolith with Wolverine, PostgreSQL, and Clean Architecture. Each file focuses on a specific architectural layer or concern, allowing AI agents to selectively read only what's needed for their current task.

## How to Use This Index

1. **Read this file first** to understand what each pattern file contains
2. **Identify which patterns you need** based on your current task
3. **Read only those specific files** to minimize context usage
4. **Copy and adapt patterns** as needed for your implementation

## Pattern Files

### [APPLICATION_COMPOSITION_ROOT.md](./APPLICATION_COMPOSITION_ROOT.md)
**When to read:** Setting up a new project or adding modules to Program.cs

**Contains:**
- Complete Program.cs setup with Wolverine and SQL database
- Module ServiceCollectionExtensions (Infrastructure and Application layers)
- AssemblyMarker pattern for Wolverine discovery
- Configuration of multiple modules with a single message bus

**Key patterns:**
- ASP.NET Core service registration
- Wolverine configuration with assembly discovery
- Module Infrastructure/Application service registration
- Connection string management
- Development vs Production environment configuration

---

### [SYSTEM_TESTING_INFRASTRUCTURE.md](./SYSTEM_TESTING_INFRASTRUCTURE.md)
**When to read:** Setting up system/integration tests or creating test infrastructure

**Contains:**
- DatabaseFixture with Testcontainers (PostgreSQL)
- BaseSystemTest abstract class for all system tests
- SystemTests.csproj configuration
- Test helper classes for reusable test operations

**Key patterns:**
- PostgreSQL container setup with Testcontainers
- WebApplicationFactory configuration
- FakeTimeProvider for deterministic testing
- Service replacement pattern (mocking external services)
- Database migration in tests
- Database clearing between tests
- JSON serialization helpers (ToJsonContent/FromJsonAsync)

---

### [DOMAIN_LAYER_PATTERNS.md](./DOMAIN_LAYER_PATTERNS.md)
**When to read:** Creating domain models, aggregates, value objects, or domain events

**Contains:**
- Strongly-typed ID (Guid-based) with Result pattern
- Value Object with validation
- Aggregate Root with domain events
- Entity (non-aggregate root)
- Domain Event definition
- QueryCriteria with fluent builder

**Key patterns:**
- Immutable value objects (readonly record struct)
- Factory methods with validation (Result<T>)
- Private constructors forcing factory method usage
- Domain event publishing from aggregates
- Encapsulation of business rules
- QueryCriteria for complex repository queries

---

### [APPLICATION_LAYER_PATTERNS.md](./APPLICATION_LAYER_PATTERNS.md)
**When to read:** Implementing command/query handlers or cross-module communication

**Contains:**
- Command Handler (Wolverine static method pattern)
- Query Handler (CQRS read operations)
- Domain-to-Integration Event Handler
- Integration Event Handler (reacting to other modules)
- Sort Parameter Parser

**Key patterns:**
- Wolverine static handler methods
- Result<T> return pattern
- Cross-module communication via IMessageBus
- TimeProvider for testable timestamps
- Domain event to integration event conversion
- Loading aggregates for consistency (not bulk operations)
- Parsing and validating query parameters

---

### [INFRASTRUCTURE_LAYER_PATTERNS.md](./INFRASTRUCTURE_LAYER_PATTERNS.md)
**When to read:** Setting up database, repositories, EF Core configurations, or external service adapters

**Contains:**
- DbContext with automatic domain event publishing
- EF Core entity configuration (strongly-typed IDs, value objects, owned entities)
- Repository implementation
- Adapter implementation (external services)
- Cross-Module Data Adapter (fetching data from other modules)

**Key patterns:**
- Domain event collection and publishing in SaveChangesAsync
- Value object conversions in EF Core
- Check constraints for data integrity
- Owned entities (OwnsMany/OwnsOne)
- Repository with QueryCriteria pattern
- Port/Adapter pattern for external services
- IMessageBus for cross-module data access

---

### [API_LAYER_PATTERNS.md](./API_LAYER_PATTERNS.md)
**When to read:** Creating REST API controllers or API request/response structures

**Contains:**
- Thin Controller pattern
- API Structures file organization
- Error handling (Result<T> to HTTP status codes)

**Key patterns:**
- Controller depending only on IMessageBus
- ProducesResponseType documentation
- Map API DTO → Command → Result → API Response
- Centralized error handling with ErrorType mapping
- Separate ApiStructures file for DTOs
- ValidationProblemDetails for validation errors
- CreatedAtAction for POST endpoints

---

### [CONTRACT_LAYER_PATTERNS.md](./CONTRACT_LAYER_PATTERNS.md)
**When to read:** Defining commands, queries, results, or integration events

**Contains:**
- Command/Query definition (with required modifier)
- Result type (DTOs returned from handlers)
- Integration Event (cross-module communication)

**Key patterns:**
- `required` modifier for mandatory properties
- `{get; init;}` for immutability
- Default values for reference types in results
- IntegrationEvent base class with OccurredOn
- Past tense naming for events
- String IDs for cross-module communication
- Single IntegrationEvents.cs file per module

---

### [TESTING_PATTERNS.md](./TESTING_PATTERNS.md)
**When to read:** Writing unit tests, system tests, or test object builders

**Contains:**
- Test Object Builder pattern (fluent API)
- System Test example (full HTTP request/response)
- Theory Test for validation scenarios

**Key patterns:**
- Fluent builder with sensible defaults
- "Assert only what you arrange" principle
- Arrange/Act/Assert structure
- Test helpers for setup (e.g., CreateCustomerAsync)
- FakeTimeProvider for deterministic time
- Theory tests with InlineData
- BaseSystemTest inheritance

---

### [CROSS_CUTTING_PATTERNS.md](./CROSS_CUTTING_PATTERNS.md)
**When to read:** Implementing utility/extension methods or working with the Result pattern

**Contains:**
- Result Pattern Extension Methods (GetValueOrThrow)

**Key patterns:**
- GetValueOrThrow for EF Core conversions
- GetValueOrThrow for test builders
- Informative error messages for debugging
- When to use exceptions vs Result pattern

---

## Common Task Scenarios

### "I need to add a new module to the system"
**Read:** APPLICATION_COMPOSITION_ROOT.md

### "I need to create a new aggregate with domain events"
**Read:** DOMAIN_LAYER_PATTERNS.md

### "I need to implement a command handler"
**Read:** APPLICATION_LAYER_PATTERNS.md

### "I need to set up the database context and repositories"
**Read:** INFRASTRUCTURE_LAYER_PATTERNS.md

### "I need to create REST API endpoints"
**Read:** API_LAYER_PATTERNS.md, CONTRACT_LAYER_PATTERNS.md

### "I need to set up system tests"
**Read:** SYSTEM_TESTING_INFRASTRUCTURE.md, TESTING_PATTERNS.md

### "I need modules to communicate with each other"
**Read:** APPLICATION_LAYER_PATTERNS.md (Integration Event Handler), CONTRACT_LAYER_PATTERNS.md (Integration Event)

### "I need to integrate an external service (email, payment, etc.)"
**Read:** INFRASTRUCTURE_LAYER_PATTERNS.md (Adapter Implementation)

---

## Related Documentation

For broader architectural concepts and principles, see:
- **[ARCHITECTURE.md](../../ARCHITECTURE.md)** - Modular monolith architecture, Clean Architecture layers, CQRS
- **[CODING_CONVENTIONS.md](../../CODING_CONVENTIONS.md)** - DDD patterns, naming conventions, error handling
- **[TESTING_CONVENTIONS.md](../../TESTING_CONVENTIONS.md)** - Test Diamond strategy, test organization
- **[REST_CONVENTIONS.md](../../REST_CONVENTIONS.md)** - API design standards, versioning, JSON conventions

---

## Pattern File Sizes

Approximate line counts for each file (to help estimate context usage):

- APPLICATION_COMPOSITION_ROOT.md: ~230 lines
- SYSTEM_TESTING_INFRASTRUCTURE.md: ~410 lines
- DOMAIN_LAYER_PATTERNS.md: ~540 lines
- APPLICATION_LAYER_PATTERNS.md: ~490 lines
- INFRASTRUCTURE_LAYER_PATTERNS.md: ~560 lines
- API_LAYER_PATTERNS.md: ~360 lines
- CONTRACT_LAYER_PATTERNS.md: ~190 lines
- TESTING_PATTERNS.md: ~260 lines
- CROSS_CUTTING_PATTERNS.md: ~80 lines
