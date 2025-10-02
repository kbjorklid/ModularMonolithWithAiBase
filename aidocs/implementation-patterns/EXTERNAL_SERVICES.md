# External Services Patterns

This file contains patterns for integrating with external services using the Ports and Adapters pattern.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - Ports and adapters

---

## Overview

External service integration follows the Ports and Adapters pattern:

1. **Application Layer**: Port interface defines what the application needs
2. **Infrastructure Layer**: Adapter implements the port for a specific technology
3. **Dependency Injection**: Wire up the adapter

This allows swapping implementations (SendGrid → AWS SES) without changing application code.

---

## Port Interface (Application Layer)

**Purpose:** Define what the application needs from an external service.

**When to Use:** For any external service integration (email, payment, SMS, AI, etc.).

**Location:** `{ModuleName}.Application/Ports/I{ServiceName}Port.cs`

**Example:**

```csharp
using Base.Domain.Result;

namespace Orders.Application.Ports;

/// <summary>
/// Port for sending email notifications.
/// </summary>
public interface IEmailSenderPort
{
    Task<Result> SendOrderConfirmationAsync(
        string toEmail,
        string orderNumber,
        CancellationToken cancellationToken = default);

    Task<Result> SendOrderCancellationAsync(
        string toEmail,
        string orderNumber,
        string reason,
        CancellationToken cancellationToken = default);
}
```

**Key Points:**
- **Interface**: Define contract, not implementation
- **Result return type**: Return Result for error handling
- **Application-focused**: Methods match application needs, not external API
- **CancellationToken**: Support async cancellation

---

## Adapter Implementation (Infrastructure Layer)

**Purpose:** Implement port interface to integrate with external services.

**When to Use:** For any external service integration.

**Location:** `{ModuleName}.Infrastructure/{Technology}Adapter.cs`

**Example:**

```csharp
using Orders.Application.Ports;
using Base.Domain.Result;

namespace Orders.Infrastructure;

/// <summary>
/// SendGrid implementation of the email sender port.
/// </summary>
internal sealed class SendGridAdapter : IEmailSenderPort
{
    private readonly string _apiKey;

    public SendGridAdapter(IConfiguration configuration)
    {
        _apiKey = configuration["SendGrid:ApiKey"]
            ?? throw new Exception("SendGrid API key not configured");
    }

    public async Task<Result> SendOrderConfirmationAsync(
        string toEmail,
        string orderNumber,
        CancellationToken cancellationToken = default)
    {
        try
        {
            // SendGrid-specific implementation
            var client = new SendGridClient(_apiKey);
            var message = new SendGridMessage
            {
                From = new EmailAddress("orders@company.com", "Order System"),
                Subject = $"Order Confirmation - {orderNumber}",
                PlainTextContent = $"Your order {orderNumber} has been confirmed."
            };
            message.AddTo(toEmail);

            var response = await client.SendEmailAsync(message, cancellationToken);

            if (!response.IsSuccessStatusCode)
            {
                return new Error(
                    "EmailSender.SendFailed",
                    $"Failed to send email: {response.StatusCode}",
                    ErrorType.Failure);
            }

            return Result.Success();
        }
        catch (Exception ex)
        {
            return new Error(
                "EmailSender.Exception",
                $"Email sending exception: {ex.Message}",
                ErrorType.Failure);
        }
    }

    public async Task<Result> SendOrderCancellationAsync(
        string toEmail,
        string orderNumber,
        string reason,
        CancellationToken cancellationToken = default)
    {
        // Similar implementation
        // ...
    }
}
```

**Key Points:**
- **internal sealed**: Adapters are implementation details
- **Naming**: {Technology}Adapter (SendGridAdapter, StripeAdapter)
- **Configuration injection**: Get settings from IConfiguration
- **Result pattern**: Return Result for error handling
- **Try-catch**: Convert exceptions to Result

---

## Adapter Registration (Infrastructure Layer)

**Purpose:** Register adapter in dependency injection container.

**Location:** `{ModuleName}.Infrastructure/ServiceCollectionExtensions.cs`

**Example:**

```csharp
using Microsoft.Extensions.DependencyInjection;
using Orders.Application.Ports;

namespace Orders.Infrastructure;

public static class ServiceCollectionExtensions
{
    public static IServiceCollection AddOrdersInfrastructureServices(
        this IServiceCollection services,
        string connectionString)
    {
        // ... DbContext registration

        // Register adapters
        services.AddScoped<IEmailSenderPort, SendGridAdapter>();

        return services;
    }
}
```

**Key Points:**
- **Interface to implementation**: IEmailSenderPort → SendGridAdapter
- **Scoped or Singleton**: Depends on the adapter
- **Easy swapping**: Change SendGridAdapter to AwsSesAdapter

---

## Common Adapter Patterns

### Email Service Adapter

```csharp
public interface IEmailSenderPort
{
    Task<Result> SendEmailAsync(string to, string subject, string body, CancellationToken ct = default);
}

internal sealed class SendGridAdapter : IEmailSenderPort
{
    // Implementation using SendGrid
}
```

### Payment Gateway Adapter

```csharp
public interface IPaymentGatewayPort
{
    Task<Result<PaymentResult>> ProcessPaymentAsync(
        decimal amount,
        string currency,
        string paymentMethodId,
        CancellationToken ct = default);

    Task<Result<RefundResult>> RefundPaymentAsync(
        string paymentId,
        decimal amount,
        CancellationToken ct = default);
}

internal sealed class StripeAdapter : IPaymentGatewayPort
{
    // Implementation using Stripe
}
```

### SMS Service Adapter

```csharp
public interface ISmsSenderPort
{
    Task<Result> SendSmsAsync(
        string phoneNumber,
        string message,
        CancellationToken ct = default);
}

internal sealed class TwilioAdapter : ISmsSenderPort
{
    // Implementation using Twilio
}
```

### AI Service Adapter

```csharp
public interface IAiServicePort
{
    Task<Result<string>> GenerateSuggestionAsync(
        string prompt,
        CancellationToken ct = default);
}

internal sealed class OpenAiAdapter : IAiServicePort
{
    // Implementation using OpenAI
}
```

---

## Testing External Services

**Purpose:** Mock external services in tests.

**Pattern:**

```csharp
// In test project
public class FakeEmailSenderPort : IEmailSenderPort
{
    public List<string> SentEmails { get; } = new();

    public Task<Result> SendOrderConfirmationAsync(
        string toEmail,
        string orderNumber,
        CancellationToken cancellationToken = default)
    {
        SentEmails.Add($"{toEmail}:{orderNumber}");
        return Task.FromResult(Result.Success());
    }

    public Task<Result> SendOrderCancellationAsync(
        string toEmail,
        string orderNumber,
        string reason,
        CancellationToken cancellationToken = default)
    {
        SentEmails.Add($"{toEmail}:{orderNumber}:{reason}");
        return Task.FromResult(Result.Success());
    }
}

// In BaseSystemTest
protected override void ConfigureServices(IServiceCollection services)
{
    // Replace real adapter with fake
    services.AddScoped<IEmailSenderPort, FakeEmailSenderPort>();
}

// In test
[Fact]
public async Task ConfirmOrder_SendsConfirmationEmail()
{
    // Arrange
    var fakeEmailSender = GetService<IEmailSenderPort>() as FakeEmailSenderPort;

    // Act
    await ConfirmOrderAsync(orderId);

    // Assert
    Assert.Contains(fakeEmailSender.SentEmails, e => e.Contains(orderId));
}
```

**Key Points:**
- **Fake implementation**: Simple in-memory implementation for tests
- **Capture calls**: Track what was called for assertions
- **Replace in DI**: Override registration in test setup

---

## Configuration

**Purpose:** Store external service settings.

**appsettings.json:**

```json
{
  "SendGrid": {
    "ApiKey": "your-api-key-here",
    "FromEmail": "noreply@company.com",
    "FromName": "Company Name"
  },
  "Stripe": {
    "SecretKey": "sk_test_...",
    "PublishableKey": "pk_test_..."
  },
  "Twilio": {
    "AccountSid": "AC...",
    "AuthToken": "...",
    "FromPhoneNumber": "+1234567890"
  }
}
```

**Configuration Class:**

```csharp
public class SendGridConfiguration
{
    public required string ApiKey { get; init; }
    public required string FromEmail { get; init; }
    public required string FromName { get; init; }
}

// In ServiceCollectionExtensions
services.Configure<SendGridConfiguration>(
    configuration.GetSection("SendGrid"));

// In adapter
public SendGridAdapter(IOptions<SendGridConfiguration> options)
{
    _config = options.Value;
}
```

---

## Error Handling

**Purpose:** Convert external errors to domain errors.

**Pattern:**

```csharp
try
{
    var response = await externalService.CallAsync();

    if (!response.IsSuccess)
    {
        return new Error(
            "ExternalService.Failed",
            $"External service failed: {response.ErrorMessage}",
            ErrorType.Failure);
    }

    return Result.Success();
}
catch (HttpRequestException ex)
{
    return new Error(
        "ExternalService.NetworkError",
        $"Network error: {ex.Message}",
        ErrorType.Failure);
}
catch (Exception ex)
{
    return new Error(
        "ExternalService.UnexpectedError",
        $"Unexpected error: {ex.Message}",
        ErrorType.Failure);
}
```

**Key Points:**
- **Try-catch**: Handle all exceptions
- **Convert to Result**: Never throw from adapter
- **Error codes**: Use consistent prefixes (ExternalService.*)
- **ErrorType.Failure**: For external failures

---
