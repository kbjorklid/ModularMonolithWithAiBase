# Testing Conventions for Claude Code

This document provides testing guidelines specifically for code generation and test writing by Claude Code.

## Quick Reference

### Testing Strategy (Test Diamond)
- **Primary**: System Tests (extensive coverage through REST APIs)
- **Secondary**: Unit Tests (only for domain logic in Aggregate Roots and Domain Services)
- **Never**: Unit tests for Value Objects

### Required Libraries
- **XUnit**: Test framework
- **NSubstitute**: Mocking framework

### Test Data Creation
- **Always use Test Object Builders** for creating test data
- **Never create helper methods** like `CreateValidUser()`
- **Only specify properties relevant to the test** ("Assert only what you arrange")

---

# Project Structure & Organization

## Test Project Structure
Tests mirror the `src` folder structure. Each Domain and Application project has a corresponding test project.

```text
tests/
├─── BuildingBlocks/
│    ├─── Base.Domain.Tests/          # Base domain logic tests
│    └─── Base.Application.Tests/     # Base application tests
├─── {ModuleName}/
│    ├─── {ModuleName}.Domain.Tests/      # Domain unit tests
│    └─── {ModuleName}.Application.Tests/ # Application unit tests
└─── SystemTests/                     # End-to-end system tests
```

## What Each Test Project Contains

### {ModuleName}.Domain.Tests
- **Purpose**: Unit tests for Aggregates and Domain Services
- **Focus**: Business logic validation
- **❌ Do NOT test**: Value Objects (tested through Aggregate Root tests)
- **Other instructions**: Aim to test as much of the aggregate as possible through the aggregate root (do not test entities that are not aggregate roots separately)

### {ModuleName}.Application.Tests  
- **Purpose**: Unit tests for Command and Query Handlers (**avoid when possible**)
- **Focus**: Complex orchestration logic that's hard to reach through REST APIs
- **Preference**: Use system tests instead - only create Application unit tests for complex logic that cannot be easily tested through the REST API

### SystemTests
- **Purpose**: End-to-end integration tests through REST APIs
- **Scope**: Complete system functionality with real database
- **Organization**: Tests organized by module/controller with endpoint-specific test files

### Projects WITHOUT Test Coverage
- **Infrastructure**: Tested through system tests
- **Contracts**: Contains only DTOs and interfaces

# System Tests (Primary Testing Strategy)

System tests exercise the complete system through REST APIs and form the bulk of our test coverage.

## System Test Requirements

### ✅ Required Practices
- **Test through REST APIs**: Exercise endpoints as external clients would
- **Use real database**: No database mocking
- **Start from empty state**: Each test sets up its own data
- **Seed data through APIs**: Use external APIs to create test data
- **Single test project**: All system tests in `SystemTests/`

### ⚠️ Mocking Guidelines
- **Minimize mocking**: Avoid where possible
- **Mock external services only**: Email sending, LLM usage, payment gateways
- **Mock background services**: Don't run them during tests; call their logic directly

### 🚫 Prohibited
- Running background services during tests
- Starting tests with pre-existing data
- Database mocking

## System Test Naming Convention

**Format**: `{EndpointAndVerb}_{Scenario}_{ExpectedOutcome}`

### Examples by HTTP Method
```csharp
// POST endpoints
PostJobs_WithMissingTitle_ReturnsBadRequest()
PostUsers_WithValidData_ReturnsCreatedWithUserId()

// GET endpoints  
GetJobById_JobExists_ReturnsOkWithJobPayload()
GetJobById_JobNotFound_ReturnsNotFound()

// PUT endpoints
PutUser_WithValidUpdate_ReturnsOkWithUpdatedUser()
PutUser_UserNotFound_ReturnsNotFound()

// DELETE endpoints
DeleteUser_UserExists_ReturnsNoContent()
DeleteUser_UserIsReferencedByOrders_ReturnsConflict()
```

## Database for system tests

System tests of modules that use a database must use Testcontainers to use the actual database type (PostgreSQL).

## System Test File Organization

When system test files become large (1000+ lines), split them by endpoint/functionality following these conventions:

### File Structure Pattern
```text
tests/SystemTests/
└── {ModuleName}/                           # Module folder (e.g., Customers, Orders)
    ├── {ModuleName}TestHelper.cs          # Shared helper methods for the module
    ├── {ModuleName}Controller{Verb}Tests.cs    # Split by HTTP verb
    ├── {ModuleName}Controller{Endpoint}Tests.cs # Or split by specific endpoint
    └── ...
```

### Examples of File Splitting
```text
tests/SystemTests/
└── Customers/
    ├── CustomersTestHelper.cs                 # Helper uses plural module name
    ├── CustomerControllerPostTests.cs         # Controller uses singular class name
    ├── CustomerControllerGetCustomerTests.cs  # Controller uses singular class name
    ├── CustomerControllerGetCustomersTests.cs # Controller uses singular class name
    └── CustomerControllerDeleteTests.cs       # Controller uses singular class name
```

### Splitting Guidelines

#### ✅ How to Split
1. **By HTTP verb**: `PostTests`, `GetTests`, `PutTests`, `DeleteTests`
2. **By endpoint specificity**: `GetCustomerTests` (single), `GetCustomersTests` (list)

#### ✅ Split Test File Requirements
- **Namespace**: Use `SystemTests.{ModuleName}` (e.g., `SystemTests.Customers`)
- **Base class**: Inherit from `BaseSystemTest` and implement `IAsyncLifetime`
- **Shared helpers**: Use module-specific helper class for common operations

#### ✅ Helper Class Guidelines
- **Static class**: No state, only utility methods
- **Module-specific**: One helper per module (CustomerTestHelper, OrderTestHelper, etc.)
- **Location**: Place in module folder alongside test files
- **Naming**: `{ModuleName_Singular}TestHelper.cs`
- **Purpose**: Common operations like creating test data via APIs

#### ❌ What NOT to Put in Helper Classes
- Test assertions (keep in individual test methods)
- Test setup that's specific to one test file
- Complex business logic (helpers should be simple utilities)

# Unit Tests (Strategic Coverage Only)

Unit tests provide targeted coverage for critical domain logic following the test diamond strategy.

## When to Create Unit Tests

### ✅ ALWAYS Unit Test
- **Aggregate Root business logic**: Extensively test all domain rules
- **Domain Service logic**: Extensively test domain orchestration

### ❌ AVOID Unit Testing (Prefer System Tests)
- **Value Objects**: Covered through Aggregate Root and system tests
- **Application Services**: Use system tests instead (only unit test if logic is complex and hard to reach via REST API)
- **Infrastructure components**: Use system tests instead

### 🤔 Only if User Explicitly Requests
- Any other logic not listed above

## Unit Test Naming Convention

**Format**: `{MethodToTest}_{Scenario}_{ExpectedOutcome}`

### Examples by Method Type
```csharp
// Boolean methods
IsPremium_UserHasRecentPurchase_ReturnsTrue()
IsPremium_UserHasNoRecentPurchase_ReturnsFalse()

// Void methods with exceptions
DeactivateUser_UserNotFound_ThrowsUserNotFoundException()
DeactivateUser_ValidUser_DeactivatesSuccessfully()

// Methods returning values
CalculateDiscount_PremiumUser_ReturnsDiscountedPrice()
CalculateDiscount_RegularUser_ReturnsFullPrice()

// Methods with state changes
AddItemToCart_ValidItem_AddsItemAndIncreasesTotalPrice()
AddItemToCart_DuplicateItem_ThrowsDuplicateItemException()
```


# Test Implementation Guidelines

## Required Test Structure
- **Use AAA pattern**: Add inline comments for Arrange, Act, and Assert sections
- **Use Test Object Builders**: Always use builders for test data creation
- **Use Theory Tests for Data Validation**: Prefer `[Theory]` with `[InlineData]` for testing multiple validation scenarios

## Test Object Builders (Mandatory Pattern)

### ✅ Always Use Builders For Test Data

Test Object Builders are the **standard approach** for ALL test data creation, not an optional pattern.

```csharp
// ✅ Simple with defaults
var order = new OrderBuilder().Build();

// ✅ Customized with fluent API
var order = new OrderBuilder()
    .WithProduct(new ProductBuilder()
        .WithName("Laptop Computer")
        .WithCategory("Electronics")
        .Build())
    .Build();
```

### ❌ Do not use static methods that could be replaced with Builder usage
```csharp
// ❌ Don't do this
var customer = CreateValidCustomer("John", "Doe");

// ✅ Do this instead
var customer = new CustomerBuilder().WithFirstName("John").WithLastName("Doe").Build();
```

### 🎯 Key Principle: "Assert Only What You Arrange"
Only specify properties that are relevant to your specific test:

```csharp
// ✅ Only specify what you're testing
var customer = new CustomerBuilder().WithFirstName("John").Build();

// ❌ Don't specify irrelevant properties
var customer = new CustomerBuilder()
    .WithFirstName("John")
    .WithLastName("irrelevant")  // Not testing this
    .WithAge(25)                 // Not testing this
    .Build();
```

### Use Inline Literals in Assertions

**Principle**: Prefer inline literal values in assertions over introducing variables, making tests more direct and readable.

**Why**: Variables add indirection and cognitive load. Inline literals clearly show what the test expects without requiring readers to track variable definitions.

#### ✅ Preferred: Inline Literals
```csharp
// ✅ Direct and clear - no variables to track
public void ChangeEmail_WithValidNewEmail_UpdatesEmailSuccessfully()
{
    // Arrange
    Customer customer = new CustomerBuilder().Build();

    // Act
    Result result = customer.ChangeEmail("newemail@example.com");

    // Assert
    Assert.True(result.IsSuccess);
    Assert.Equal("newemail@example.com", customer.Email.Value.Address);
}

// ✅ Multiple assertions with literals
public void CreateCustomer_WithValidData_SetsAllPropertiesCorrectly()
{
    // Arrange & Act
    var customer = new Customer(new CustomerId(Guid.NewGuid()), "john.doe@example.com", "John Doe");

    // Assert
    Assert.Equal("john.doe@example.com", customer.Email.Value);
    Assert.Equal("John Doe", customer.Name.Value);
    Assert.Equal(CustomerStatus.Active, customer.Status);
}
```

#### ❌ Avoid: Unnecessary Variables
```csharp
// ❌ Extra variables create indirection
public void ChangeEmail_WithValidNewEmail_UpdatesEmailSuccessfully()
{
    // Arrange
    Customer customer = new CustomerBuilder().Build();
    string newEmail = "newemail@example.com";  // Unnecessary variable

    // Act
    Result result = customer.ChangeEmail(newEmail);

    // Assert
    Assert.True(result.IsSuccess);
    Assert.Equal(newEmail, customer.Email.Value.Address);  // Now reader must track variable
}
```

#### 🎯 When Variables Are Acceptable

Use variables only when they provide genuine value:

```csharp
// ✅ Variable justified - used in multiple places AND complex
public void ProcessOrder_WithMultipleItems_CalculatesTotalCorrectly()
{
    // Arrange
    decimal itemPrice = 19.99m;  // Used 3 times, easier than repeating literal
    var order = new OrderBuilder()
        .WithItem("Product A", itemPrice)
        .WithItem("Product B", itemPrice)
        .WithItem("Product C", itemPrice)
        .Build();

    // Act
    order.ProcessOrder();

    // Assert
    Assert.Equal(itemPrice * 3, order.Total);
}

// ✅ Variable justified - complex construction
public void ValidateEmail_WithLongDomain_RejectsCorrectly()
{
    // Arrange
    string longDomain = new string('a', 64) + ".com";  // Complex to inline
    
    // Act
    Result result = Email.Create($"user@{longDomain}");

    // Assert
    Assert.False(result.IsSuccess);
    Assert.Contains("domain too long", result.Error);
}
```

#### 🎯 Exception: Extract Result Values to Reduce Repetition

When testing methods that return `Result<T>`, extract the value to avoid repetitive `result.Value` calls that hurt readability:

```csharp
// ❌ Repetitive Result.Value access creates noise
public void Register_WithValidData_CreatesUserSuccessfully()
{
    // Act
    Result<User> result = User.Register("john.doe@example.com", "johndoe");

    // Assert
    Assert.True(result.IsSuccess);
    Assert.Equal("john.doe@example.com", result.Value.Email.Value.Address);
    Assert.Equal("johndoe", result.Value.UserName.Value);
}

// ✅ Extract value once for cleaner assertions
public void Register_WithValidData_CreatesUserSuccessfully()
{
    // Act
    Result<User> result = User.Register("john.doe@example.com", "johndoe");

    // Assert
    Assert.True(result.IsSuccess);
    User user = result.Value;
    Assert.Equal("john.doe@example.com", user.Email.Value.Address);
    Assert.Equal("johndoe", user.UserName.Value);
}

// ✅ For error cases, extract error for clarity
public void Register_WithInvalidEmail_ReturnsValidationError()
{
    // Act
    Result<User> result = User.Register("invalid-email", "johndoe");

    // Assert
    Assert.False(result.IsSuccess);
    string error = result.Error;
    Assert.Contains("Invalid email format", error);
}
```


### 🏗️ Builder Nesting Rules

**Use builders at every level** for complex nested structures:
```csharp
// ✅ Builders all the way down
.WithComplexProperty(
    new ComplexObjectBuilder().WithRelevantField("value").Build(),
    new ComplexObjectBuilder().WithDifferentField("other").Build()
)

// ❌ Mixed builder/manual construction
.WithComplexProperty(
    ("manual", new[] { "construction" }),
    ("makes", new[] { "tests", "harder", "to", "read" })
)
```

### 🚫 Builder Restrictions

**Don't use Builders in 'Act' section**:
```csharp
// ✅ Act - Test the actual code
var userId = new UserId(guid);

// ❌ Act - Don't hide the code being tested  
UserId userId = UserIdBuilder.Create().WithValue(guid).Build();
```

### 📝 Discard Pattern for Unused Return Values

When calling methods that return values you don't need in tests, use the discard pattern (`_`) instead of creating unused variables:

```csharp
// ✅ Use discard pattern for unused return values
_ = await OrdersTestHelper.CreateOrderAsync(HttpClient, customerId, "Laptop Order");

// ❌ Don't create unused variables
CreateOrderResult unusedResult = await OrdersTestHelper.CreateOrderAsync(HttpClient, customerId, "Laptop Order");
```

**When to use discards**:
- Setting up test data where you only need the side effects (data creation)
- Calling methods for their side effects but not using the return value
- Any scenario where you must call a method but the return value is irrelevant to the test

**When NOT to use discards**:
- When you need the return value for assertions or further test logic
- In the 'Act' section when testing the method that returns the value you're interested in

**Don't use builders for simple constructor calls**:
```csharp
// ✅ Direct constructor when available
var email = new Email("some.address@test.com");

// ❌ Unnecessary builder usage
Email email = new EmailBuilder().WithAddress("some.address@test.com").Build();
```
**Exception: Use builders when parameter value is irrelevant**:
```csharp
// ✅ Use builder to "hide" irrelevant values
Email email = new EmailBuilder().Build();

// ❌ Noise by having to define parameter value not used by test
var email = new Email("this.address.is.not.relevant.to.this@test.com");
```

## Theory Tests for Data Validation (Recommended Pattern)

For validation testing scenarios with multiple test cases, use `[Theory]` tests with `[InlineData]` attributes instead of multiple individual `[Fact]` tests.

### ✅ When to Use Theory Tests

Use `[Theory]` tests for:
- **Input validation scenarios**: Testing multiple invalid/valid input combinations
- **Boundary condition testing**: Testing values around validation boundaries
- **Format validation**: Testing various invalid formats (emails, usernames, etc.)
- **JSON/request validation**: Testing malformed request data
- **Any scenario with 3+ similar test cases** that follow the same test pattern

### ✅ Theory Test Benefits

- **Maintainability**: Add new test cases by simply adding `[InlineData]` attributes
- **Readability**: Related test cases grouped together, easier to see coverage patterns
- **Less duplication**: Single test method handles multiple scenarios
- **Cleaner test output**: Theory tests show individual parameterized results

### ✅ Theory Test Examples

#### Email Validation Theory Test
```csharp
[Theory]
[InlineData("invalid-email")]
[InlineData("")]
[InlineData("   ")]
[InlineData("\t\t")]
[InlineData("testexample.com")]
[InlineData("test@")]
[InlineData("@example.com")]
[InlineData("test@@example.com")]
[InlineData(".test@example.com")]
public async Task PostCustomers_WithInvalidEmail_ReturnsBadRequest(string invalidEmail)
{
    // Arrange
    AddCustomerCommand command = new AddCustomerCommandBuilder()
        .WithEmail(invalidEmail)
        .Build();

    // Act
    HttpResponseMessage response = await HttpClient.PostAsync("/api/v1/customers", ToJsonContent(command));

    // Assert
    Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
}
```

#### Username Validation Theory Test
```csharp
[Theory]
[InlineData("")]
[InlineData("   ")]
[InlineData("\t\t")]
[InlineData("ab")]
[InlineData("a")]
[InlineData("user name")]
[InlineData("user@name!")]
[InlineData("_username")]   
[InlineData("username_")]  
[InlineData("-username")]
[InlineData("username-")]
public async Task PostCustomers_WithInvalidUserName_ReturnsBadRequest(string invalidUserName)
{
    // Arrange
    AddCustomerCommand command = new AddCustomerCommandBuilder()
        .WithUserName(invalidUserName)
        .Build();

    // Act
    HttpResponseMessage response = await HttpClient.PostAsync("/api/v1/customers", ToJsonContent(command));

    // Assert
    Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
}
```

#### JSON Format Validation Theory Test
```csharp
[Theory]
[InlineData("""{"email": null, "userName": "testuser"}""")]
[InlineData("""{"email": "test@example.com", "userName": null}""")]
[InlineData("""{"email": "test@example.com", "userName": "testuser" """)]    // Missing closing brace
[InlineData("""["email", "userName"]""")]                                     // Wrong JSON structure
[InlineData("""{"userName": "testuser"}""")]                                 // Missing email property
[InlineData("""{"email": "test@example.com"}""")]                           // Missing userName property
[InlineData("""{}""")]                                                       // Empty object
[InlineData("""{email: "test@example.com", userName: "testuser"}""")]       // Unquoted properties
[InlineData("""{"email": "test@example.com", "userName": "testuser",}""")]  // Trailing comma
public async Task PostCustomers_WithInvalidJsonData_ReturnsBadRequest(string jsonData)
{
    // Arrange
    var content = new StringContent(jsonData, Encoding.UTF8, "application/json");

    // Act
    HttpResponseMessage response = await HttpClient.PostAsync("/api/v1/customers", content);

    // Assert
    Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
}
```

### ❌ Avoid: Multiple Individual Facts for Same Pattern

```csharp
// ❌ Don't create separate [Fact] methods for each validation case
[Fact]
public async Task PostCustomers_WithEmptyEmail_ReturnsBadRequest() { /* ... */ }

[Fact]
public async Task PostCustomers_WithInvalidEmailFormat_ReturnsBadRequest() { /* ... */ }

[Fact]
public async Task PostCustomers_WithEmailMissingAtSymbol_ReturnsBadRequest() { /* ... */ }

// ... 10 more similar methods

// ✅ Use a single Theory test instead (see examples above)
```

### 🎯 When to Still Use Individual Fact Tests

Use individual `[Fact]` tests when:
- **Complex setup required**: Different test cases need significantly different arrangements
- **Different assertions**: Test cases validate different aspects or outcomes
- **Dynamic data generation**: Test data requires complex construction (e.g., `new string('a', 51)`)
- **Single unique scenario**: Only one test case exists for the scenario

---

# Boundary Condition Analysis

When testing validation logic, use **boundary condition analysis** to determine which test cases are necessary.

## Key Principle

Test **boundary values** that determine success/failure transitions, plus **special/unexpected cases** that may trigger different validation logic. Avoid redundant test cases within the same validation category.

## Examples

### ✅ Boundary Testing - Username Length (min 3 characters)
```csharp
// ✅ Test boundary values
CreateCustomer_WithUsernameTwoCharacters_ReturnsValidationError()    // Just below boundary
CreateCustomer_WithUsernameThreeCharacters_CreatesCustomerSuccessfully() // At boundary

// ✅ Test special cases
CreateCustomer_WithEmptyUsername_ReturnsValidationError()            // Empty string (different validation)
CreateCustomer_WithNullUsername_ReturnsValidationError()             // Null (different validation)

// ❌ Redundant - same validation category as "2 characters"
CreateCustomer_WithUsernameOneCharacter_ReturnsValidationError()
```

### ✅ Boundary Testing - Age Range (18-65)
```csharp
// ✅ Test boundaries
CreateCustomer_WithAge17_ReturnsValidationError()        // Just below minimum
CreateCustomer_WithAge18_CreatesCustomerSuccessfully()   // At minimum boundary
CreateCustomer_WithAge65_CreatesCustomerSuccessfully()   // At maximum boundary
CreateCustomer_WithAge66_ReturnsValidationError()        // Just above maximum

// ✅ Test special/unexpected cases
CreateCustomer_WithAge0_ReturnsValidationError()         // Zero (may have different validation)
CreateCustomer_WithAgeNegative1_ReturnsValidationError() // Negative (may have different validation)

// ❌ Redundant - same validation category
CreateCustomer_WithAge16_ReturnsValidationError()        // Same as age 17 test
CreateCustomer_WithAge25_CreatesCustomerSuccessfully()   // Same as age 18 test
```

### ✅ Boundary Testing - Collection Size (max 10 items)
```csharp
// ✅ Essential boundaries
AddItems_With10Items_AddsAllItemsSuccessfully()      // At boundary
AddItems_With11Items_ReturnsValidationError()        // Just over boundary

// ✅ Special cases
AddItems_WithEmptyCollection_HandlesEmptyCollection() // Empty (may have special logic)
AddItems_WithNullCollection_ReturnsValidationError() // Null (different validation)

// ❌ Usually redundant
AddItems_With9Items_AddsAllItemsSuccessfully()       // Same category as 10 items
```

## Special Cases to Always Consider

Beyond boundary values, test these **special/unexpected cases** when they could trigger different validation paths:

- **Zero values**: `0`, `0.0`, empty collections
- **Negative values**: `-1`, negative amounts
- **Null values**: `null` references
- **Empty values**: empty strings `""`, empty collections `[]`
- **Extreme values**: `int.MaxValue`, very large numbers
- **Invalid formats**: malformed emails, invalid dates

## Discouraged Test Categories

Avoid these types of tests as they add little value and create maintenance overhead:

### ❌ Content-Type and Header Validation Tests
These tests check ASP.NET Core framework behavior rather than business logic:
- Accept header validation (framework handles this)
- Content-Type validation (framework handles this) 
- HTTP method validation on wrong endpoints (framework handles this)

**Why discouraged**: These tests verify framework behavior, not application business logic. The framework already handles these scenarios correctly.

### ❌ Concurrent Operation Tests
Avoid testing race conditions and concurrent operations in system tests:
- Concurrent user creation with same data
- Race condition testing
- Thread safety validation

**Why discouraged**: These tests are flaky, hard to reproduce consistently, and race conditions should be prevented at the database/application design level (unique constraints, proper locking) rather than tested.

## When to Include Additional Test Cases

Add non-boundary test cases only when there's **distinct business logic** at specific values:

```csharp
// ✅ Justified - special business rule at specific value
CalculateDiscount_With100DollarPurchase_AppliesBronzeDiscount()   // $100 triggers bronze
CalculateDiscount_With500DollarPurchase_AppliesSilverDiscount()   // $500 triggers silver  
CalculateDiscount_With1000DollarPurchase_AppliesGoldDiscount()    // $1000 triggers gold

// Each threshold has different business logic, so all values are meaningful
```

## Decision Framework

```
Is this a validation boundary (min/max/length/range)?
├─ YES → Test just below/at boundary + special cases (null, zero, negative)
└─ NO → Does this value trigger different business logic?
   ├─ YES → Include test for this specific business rule
   └─ NO → Skip - covered by boundary/special case tests
```

---

# Quick Decision Guide

## "Should I write tests for this?"

```
Is it an Aggregate Root or Domain Service?
├─ YES → Write unit tests
└─ NO → Is it a Value Object?
   ├─ YES → No tests (covered by Aggregate Root tests)
   └─ NO → Is it Infrastructure/Application layer?
      ├─ YES → Use system tests only  
      └─ NO → Use system tests only
```

## "What type of test should I write?"

```
Testing through REST API endpoints?
├─ YES → System Test
└─ NO → Testing domain logic directly?
   ├─ YES → Unit Test (if Aggregate Root/Domain Service)
   └─ NO → Don't test (or use system tests)
```

## "How do I name my test?"

```
System Test: {EndpointAndVerb}_{Scenario}_{ExpectedOutcome}
Example: PostCustomers_WithInvalidEmail_ReturnsBadRequest

Unit Test: {MethodToTest}_{Scenario}_{ExpectedOutcome}
Example: CalculateDiscount_PremiumCustomer_ReturnsDiscountedPrice
```

## "Should I use [Fact] or [Theory] for my test?"

```
Multiple similar test cases (3+ validation scenarios)?
├─ YES → Use [Theory] with [InlineData] attributes
└─ NO → Does each test case have unique setup/assertions?
   ├─ YES → Use individual [Fact] tests
   └─ NO → Use [Theory] if similar pattern exists
```

**Examples:**
- **[Theory]**: Email validation, username validation, JSON format validation
- **[Fact]**: Duplicate email validation (requires setup), complex business logic tests

## "How do I create test data?"

```
✅ ALWAYS: Use Test Object Builders
✅ PRINCIPLE: Only specify properties relevant to the test
✅ PREFERRED: Use [Theory] tests for validation scenarios
❌ NEVER: Create helper methods like CreateValidUser()
❌ NEVER: Use builders in the 'Act' section
❌ AVOID: Multiple [Fact] tests for same validation pattern
```