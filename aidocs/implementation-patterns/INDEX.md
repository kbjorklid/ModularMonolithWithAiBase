# Implementation Patterns Index

This directory contains detailed implementation patterns for building a .NET Modular Monolith with Wolverine, PostgreSQL, and Clean Architecture. Each file focuses on a specific concern or architectural pattern, cutting through all relevant layers to show complete implementation flows.

## How to Use This Index

1. **Read this file first** to understand what each pattern file contains
2. **Identify which patterns you need** based on your current task
3. **Read only those specific files** to minimize context usage
4. **Copy and adapt patterns** as needed for your implementation

## Pattern Files (Organized by Concern)

### [CQRS_WRITE_SIDE.md](./CQRS_WRITE_SIDE.md)
**When to read:** Implementing commands (create, update, delete operations)

**Contains:**
- Command definition (Contracts)
- Command handler with Wolverine (Application)
- Aggregate operations (Domain)
- DbContext event publishing (Infrastructure)
- Repository operations (Infrastructure)
- API endpoints for write operations (API)

**Complete flow:**
API → Command → Handler → Domain → Repository → DbContext → Events

---

### [CQRS_READ_SIDE.md](./CQRS_READ_SIDE.md)
**When to read:** Implementing queries (read operations, filtering, sorting, pagination)

**Contains:**
- Query definition (Contracts)
- Result DTOs (Contracts)
- Query Context interface (Application)
- QueryCriteria pattern (Domain)
- Query handler (Application)
- API endpoints for read operations (API)
- Sorting and filtering

**Complete flow:**
API → Query → Handler → QueryContext → DTOs → Response

---

### [DOMAIN_MODELING.md](./DOMAIN_MODELING.md)
**When to read:** Creating domain models, aggregates, value objects

**Contains:**
- Strongly-typed IDs (Guid-based)
- Value Objects with validation
- Aggregate Roots
- Entities (non-aggregate root)

**Key patterns:**
- Factory methods with Result pattern
- Immutable value objects
- Encapsulation of business rules
- Private constructors

---

### [DOMAIN_EVENTS.md](./DOMAIN_EVENTS.md)
**When to read:** Implementing domain events within a module

**Contains:**
- Domain event definition (Domain)
- Raising events from aggregates (Domain)
- DbContext event publishing (Infrastructure)
- Domain event handlers (Application)

**Complete flow:**
Aggregate → AddDomainEvent → DbContext → Publish → Handler

---

### [INTEGRATION_EVENTS.md](./INTEGRATION_EVENTS.md)
**When to read:** Implementing cross-module communication

**Contains:**
- Integration event definition (Contracts)
- Domain-to-integration event handlers (Application)
- Integration event handlers (Application)
- Cross-module data adapters (Infrastructure)

**Complete flow:**
Domain Event → Convert → Integration Event → Other Module Handler

---

### [ENTITY_PERSISTENCE.md](./ENTITY_PERSISTENCE.md)
**When to read:** Setting up EF Core configurations, mappings, conversions

**Contains:**
- EF Core entity configuration
- Strongly-typed ID conversions
- Value object conversions
- Owned entities (collections)
- Check constraints
- Indexes
- Enum storage
- DateTime handling
- Optimistic concurrency

**Key patterns:**
- HasConversion for value objects
- OwnsOne/OwnsMany for complex types
- GetValueOrThrow extension
- Database-level constraints

---

### [REPOSITORY_PATTERN.md](./REPOSITORY_PATTERN.md)
**When to read:** Implementing repositories for aggregate persistence

**Contains:**
- Repository interface (Application)
- Repository implementation (Infrastructure)
- Repository with complex queries
- Repository registration (DI)
- Common repository patterns

**Key patterns:**
- Aggregate-focused methods
- Include() for navigation properties
- No SaveChangesAsync in repository

---

### [EXTERNAL_SERVICES.md](./EXTERNAL_SERVICES.md)
**When to read:** Integrating external services (email, payment, SMS, AI, etc.)

**Contains:**
- Port interface (Application)
- Adapter implementation (Infrastructure)
- Adapter registration (DI)
- Common adapter patterns
- Testing external services
- Configuration
- Error handling

**Key patterns:**
- Ports and Adapters pattern
- Result pattern for error handling
- Fake implementations for testing

---

### [VALIDATION_AND_ERRORS.md](./VALIDATION_AND_ERRORS.md)
**When to read:** Implementing validation or working with the Result pattern

**Contains:**
- Result pattern
- Value object validation
- Strongly-typed ID validation
- Error types
- GetValueOrThrow extension
- Command/query handler validation
- Testing validation

**Key patterns:**
- Result<T> vs Result
- ErrorType mapping to HTTP status codes
- Private constructors + Create factory methods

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

## Supporting Files (Infrastructure Setup)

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

## Common Task Scenarios

### "I need to add a create/update/delete command"
**Read:** [CQRS_WRITE_SIDE.md](./CQRS_WRITE_SIDE.md), [DOMAIN_MODELING.md](./DOMAIN_MODELING.md)

### "I need to add a read/query operation"
**Read:** [CQRS_READ_SIDE.md](./CQRS_READ_SIDE.md)

### "I need to create a new aggregate with domain events"
**Read:** [DOMAIN_MODELING.md](./DOMAIN_MODELING.md), [DOMAIN_EVENTS.md](./DOMAIN_EVENTS.md)

### "I need modules to communicate with each other"
**Read:** [INTEGRATION_EVENTS.md](./INTEGRATION_EVENTS.md)

### "I need to set up the database context and repositories"
**Read:** [ENTITY_PERSISTENCE.md](./ENTITY_PERSISTENCE.md), [REPOSITORY_PATTERN.md](./REPOSITORY_PATTERN.md)

### "I need to integrate an external service (email, payment, etc.)"
**Read:** [EXTERNAL_SERVICES.md](./EXTERNAL_SERVICES.md)

### "I need to implement validation or error handling"
**Read:** [VALIDATION_AND_ERRORS.md](./VALIDATION_AND_ERRORS.md)

### "I need to set up system tests"
**Read:** [SYSTEM_TESTING_INFRASTRUCTURE.md](./SYSTEM_TESTING_INFRASTRUCTURE.md), [TESTING_PATTERNS.md](./TESTING_PATTERNS.md)

### "I need to add a new module to the system"
**Read:** [APPLICATION_COMPOSITION_ROOT.md](./APPLICATION_COMPOSITION_ROOT.md)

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

- CQRS_WRITE_SIDE.md: ~580 lines
- CQRS_READ_SIDE.md: ~420 lines
- DOMAIN_MODELING.md: ~420 lines
- DOMAIN_EVENTS.md: ~210 lines
- INTEGRATION_EVENTS.md: ~270 lines
- ENTITY_PERSISTENCE.md: ~460 lines
- REPOSITORY_PATTERN.md: ~250 lines
- EXTERNAL_SERVICES.md: ~350 lines
- VALIDATION_AND_ERRORS.md: ~320 lines
- TESTING_PATTERNS.md: ~260 lines
- APPLICATION_COMPOSITION_ROOT.md: ~230 lines
- SYSTEM_TESTING_INFRASTRUCTURE.md: ~410 lines

---
