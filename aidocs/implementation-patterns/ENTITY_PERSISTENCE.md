# Entity Persistence Patterns

This file contains patterns for configuring EF Core entity mappings, including strongly-typed IDs, value objects, and owned entities.

**Related Documentation:**
- [INDEX.md](./INDEX.md) - Overview of all pattern files
- [ARCHITECTURE.md](../../ARCHITECTURE.md) - Infrastructure layer

---

## EF Core Entity Configuration

**Purpose:** Configure EF Core entity mapping, including value object conversions and owned entities.

**When to Use:** Every aggregate root needs an IEntityTypeConfiguration.

**Complete Example:**

```csharp
using Base.Infrastructure.Extensions;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Orders.Domain;

namespace Orders.Infrastructure.Configurations;

/// <summary>
/// EF Core entity configuration for the Order aggregate root.
/// </summary>
internal sealed class OrderEntityConfiguration : IEntityTypeConfiguration<Order>
{
    public void Configure(EntityTypeBuilder<Order> builder)
    {
        // Table and schema configuration with constraints
        builder.ToTable("Orders", "Orders", t =>
        {
            // Database-level constraints for data integrity
            t.HasCheckConstraint("CK_Orders_CustomerId_NotEmpty",
                "\"CustomerId\" != '00000000-0000-0000-0000-000000000000'");

            t.HasCheckConstraint("CK_Orders_Id_NotEmpty",
                "\"Id\" != '00000000-0000-0000-0000-000000000000'");
        });

        // Primary key
        builder.HasKey(o => o.Id);

        // Strongly-typed ID conversion
        builder.Property(o => o.Id)
            .HasConversion(
                id => id.Value,  // To database (Guid)
                guid => OrderId.FromGuid(guid)
                    .GetValueOrThrow($"Invalid OrderId found in database: {guid}"))  // From database
            .HasColumnName("Id");

        // Foreign key ID conversion
        builder.Property(o => o.CustomerId)
            .HasConversion(
                customerId => customerId.Value,
                guid => CustomerId.FromGuid(guid)
                    .GetValueOrThrow($"Invalid CustomerId found in database: {guid}"))
            .HasColumnName("CustomerId")
            .IsRequired();

        // Enum conversion (store as string for readability)
        builder.Property(o => o.Status)
            .HasConversion<string>()
            .HasColumnName("Status")
            .HasMaxLength(20)
            .IsRequired();

        // DateTime configuration (PostgreSQL timestamptz)
        builder.Property(o => o.CreatedAt)
            .HasColumnName("CreatedAt")
            .HasColumnType("timestamptz")
            .IsRequired();

        builder.Property(o => o.UpdatedAt)
            .HasColumnName("UpdatedAt")
            .HasColumnType("timestamptz");

        // Configure owned entities (OrderItem)
        builder.OwnsMany(o => o.Items, itemBuilder =>
        {
            itemBuilder.ToTable("OrderItems", "Orders", t =>
            {
                t.HasCheckConstraint("CK_OrderItems_Quantity_Positive",
                    "\"Quantity\" > 0");
            });

            // Composite key (OrderItem.Id + Order.Id)
            itemBuilder.WithOwner().HasForeignKey("OrderId");
            itemBuilder.HasKey("Id", "OrderId");

            itemBuilder.Property(i => i.Id)
                .HasConversion(
                    id => id.Value,
                    guid => OrderItemId.FromGuid(guid)
                        .GetValueOrThrow($"Invalid OrderItemId: {guid}"))
                .HasColumnName("Id");

            itemBuilder.Property(i => i.ProductId)
                .HasConversion(
                    productId => productId.Value,
                    guid => ProductId.FromGuid(guid)
                        .GetValueOrThrow($"Invalid ProductId: {guid}"))
                .HasColumnName("ProductId")
                .IsRequired();

            itemBuilder.Property(i => i.Quantity)
                .HasColumnName("Quantity")
                .IsRequired();

            // Complex value object (Money)
            itemBuilder.OwnsOne(i => i.Price, priceBuilder =>
            {
                priceBuilder.Property(p => p.Amount)
                    .HasColumnName("PriceAmount")
                    .HasColumnType("decimal(18,2)")
                    .IsRequired();

                priceBuilder.Property(p => p.Currency)
                    .HasConversion<string>()
                    .HasColumnName("PriceCurrency")
                    .HasMaxLength(3)
                    .IsRequired();
            });
        });

        // Indexes for performance
        builder.HasIndex(o => o.CustomerId)
            .HasDatabaseName("IX_Orders_CustomerId");

        builder.HasIndex(o => o.CreatedAt)
            .HasDatabaseName("IX_Orders_CreatedAt");

        builder.HasIndex(o => o.Status)
            .HasDatabaseName("IX_Orders_Status");

        // Optimistic concurrency control
        builder.Property<byte[]>("Version")
            .IsRowVersion()
            .HasColumnName("Version");
    }
}
```

**Key Points:**
- **Value object conversions**: id => id.Value and guid => Id.FromGuid(guid)
- **GetValueOrThrow extension**: Unwrap Result or throw (database should be valid)
- **Check constraints**: Database-level validation for data integrity
- **Owned entities**: OwnsMany for collections, OwnsOne for value objects
- **Composite keys**: For owned entities with their own ID
- **Enum as string**: More readable in database than int
- **timestamptz**: PostgreSQL timestamp with time zone
- **Indexes**: On foreign keys and frequently queried columns
- **Row version**: Optimistic concurrency control

**Common Mistakes:**
- Forgetting conversions for strongly-typed IDs
- Not using GetValueOrThrow (database read throws unclear error)
- Forgetting indexes on foreign keys
- Using int for enums (less readable)

---

## Strongly-Typed ID Conversions

**Purpose:** Convert between strongly-typed IDs and database Guids.

**Pattern:**

```csharp
builder.Property(o => o.Id)
    .HasConversion(
        id => id.Value,  // To database: unwrap the Guid
        guid => OrderId.FromGuid(guid)  // From database: validate and wrap
            .GetValueOrThrow($"Invalid OrderId found in database: {guid}"))
    .HasColumnName("Id");
```

**Key Points:**
- **To database**: Simple unwrap (id.Value)
- **From database**: Use FromGuid factory method
- **GetValueOrThrow**: Unwrap Result or throw informative exception
- **Error message**: Include the invalid value for debugging

---

## Value Object Conversions

**Purpose:** Store value objects as primitive types in the database.

**Simple Value Object (Single Property):**

```csharp
builder.Property(c => c.Email)
    .HasConversion(
        email => email.Value,  // To database: string
        str => Email.Create(str)  // From database: validate
            .GetValueOrThrow($"Invalid Email found in database: {str}"))
    .HasColumnName("Email")
    .HasMaxLength(Email.MaxLength)
    .IsRequired();
```

**Complex Value Object (Multiple Properties) - Use OwnsOne:**

```csharp
builder.OwnsOne(o => o.Address, addressBuilder =>
{
    addressBuilder.Property(a => a.Street)
        .HasColumnName("AddressStreet")
        .HasMaxLength(100)
        .IsRequired();

    addressBuilder.Property(a => a.City)
        .HasColumnName("AddressCity")
        .HasMaxLength(50)
        .IsRequired();

    addressBuilder.Property(a => a.PostalCode)
        .HasColumnName("AddressPostalCode")
        .HasMaxLength(10)
        .IsRequired();
});
```

**Key Points:**
- **Single property**: Use HasConversion
- **Multiple properties**: Use OwnsOne
- **Column naming**: Prefix with property name for clarity
- **Validation**: Use factory method (Create) when reading from database

---

## Owned Entities (Collections)

**Purpose:** Configure owned entity collections (entities within aggregate boundary).

**Pattern:**

```csharp
builder.OwnsMany(o => o.Items, itemBuilder =>
{
    // Separate table
    itemBuilder.ToTable("OrderItems", "Orders");

    // Composite key (owned entity ID + owner ID)
    itemBuilder.WithOwner().HasForeignKey("OrderId");
    itemBuilder.HasKey("Id", "OrderId");

    // Configure properties
    itemBuilder.Property(i => i.Id)
        .HasConversion(
            id => id.Value,
            guid => OrderItemId.FromGuid(guid)
                .GetValueOrThrow($"Invalid OrderItemId: {guid}"))
        .HasColumnName("Id");

    // ... other properties
});
```

**Key Points:**
- **ToTable**: Owned entities usually go in separate table
- **WithOwner + HasForeignKey**: Establish relationship
- **Composite key**: Owned entity ID + owner foreign key
- **Schema**: Same schema as owner

---

## Check Constraints

**Purpose:** Enforce data integrity at database level.

**Pattern:**

```csharp
builder.ToTable("Orders", "Orders", t =>
{
    // Prevent empty GUIDs
    t.HasCheckConstraint("CK_Orders_Id_NotEmpty",
        "\"Id\" != '00000000-0000-0000-0000-000000000000'");

    // Ensure positive values
    t.HasCheckConstraint("CK_Orders_TotalAmount_Positive",
        "\"TotalAmount\" > 0");

    // Ensure valid enum values
    t.HasCheckConstraint("CK_Orders_Status_Valid",
        "\"Status\" IN ('Pending', 'Confirmed', 'Shipped', 'Delivered', 'Cancelled')");
});
```

**Common Constraints:**
- **Not empty GUID**: Prevent 00000000-0000-0000-0000-000000000000
- **Positive numbers**: Quantity, price, amount > 0
- **Valid enum values**: When storing as string
- **Date ranges**: StartDate < EndDate

---

## Indexes

**Purpose:** Optimize query performance.

**Pattern:**

```csharp
// Single column index
builder.HasIndex(o => o.CustomerId)
    .HasDatabaseName("IX_Orders_CustomerId");

// Composite index
builder.HasIndex(o => new { o.CustomerId, o.Status })
    .HasDatabaseName("IX_Orders_CustomerId_Status");

// Unique index
builder.HasIndex(c => c.Email)
    .IsUnique()
    .HasDatabaseName("IX_Customers_Email_Unique");
```

**When to Add Indexes:**
- **Foreign keys**: Always index foreign keys
- **Frequent filters**: Status, CreatedAt, etc.
- **Unique constraints**: Email, username, etc.
- **Composite queries**: CustomerId + Status together

**Common Mistakes:**
- Over-indexing (slows writes)
- Not indexing foreign keys
- Not naming indexes explicitly

---

## Enum Storage

**Purpose:** Store enums in a readable format.

**Pattern:**

```csharp
// Store as string (recommended)
builder.Property(o => o.Status)
    .HasConversion<string>()
    .HasColumnName("Status")
    .HasMaxLength(20)
    .IsRequired();

// Store as int (not recommended)
builder.Property(o => o.Status)
    .HasConversion<int>()
    .HasColumnName("Status")
    .IsRequired();
```

**Recommendation:**
- **Use string**: More readable, easier to debug
- **Add check constraint**: Ensure valid values
- **MaxLength**: Set to longest enum value

---

## DateTime Handling

**Purpose:** Store UTC timestamps correctly.

**Pattern (PostgreSQL):**

```csharp
builder.Property(o => o.CreatedAt)
    .HasColumnName("CreatedAt")
    .HasColumnType("timestamptz")  // timestamp with time zone
    .IsRequired();

builder.Property(o => o.UpdatedAt)
    .HasColumnName("UpdatedAt")
    .HasColumnType("timestamptz");  // Nullable for optional
```

**Key Points:**
- **timestamptz**: Stores UTC, converts to local on read
- **Required vs Optional**: Use nullable for optional timestamps
- **TimeProvider**: Use TimeProvider.GetUtcNow() in domain logic

---

## Optimistic Concurrency

**Purpose:** Detect concurrent updates to the same aggregate.

**Pattern:**

```csharp
builder.Property<byte[]>("Version")
    .IsRowVersion()
    .HasColumnName("Version");
```

**Key Points:**
- **IsRowVersion**: Automatic concurrency token
- **PostgreSQL**: Uses xmin system column
- **Throws DbUpdateConcurrencyException**: On concurrent update
- **Shadow property**: Not in domain model

---
