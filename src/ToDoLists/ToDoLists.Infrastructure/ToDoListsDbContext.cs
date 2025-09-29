using Base.Domain;
using Microsoft.EntityFrameworkCore;
using ToDoLists.Domain;
using ToDoLists.Infrastructure.Configurations;
using Wolverine;

namespace ToDoLists.Infrastructure;

/// <summary>
/// Database context for the ToDoLists module, configured for PostgreSQL with the 'ToDoLists' schema.
/// </summary>
public sealed class ToDoListsDbContext : DbContext
{
    private const int NoChanges = 0;
    private readonly IMessageBus? _messageBus;

    public ToDoListsDbContext(DbContextOptions<ToDoListsDbContext> options, IMessageBus? messageBus = null) : base(options)
    {
        _messageBus = messageBus;
    }

    public DbSet<ToDoList> ToDoLists => Set<ToDoList>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        // Apply entity configurations
        modelBuilder.ApplyConfiguration(new ToDoListEntityConfiguration());

        // Set default schema for this module as per design plan
        modelBuilder.HasDefaultSchema("ToDoLists");
    }

    public override async Task<int> SaveChangesAsync(CancellationToken cancellationToken = default)
    {
        List<IDomainEvent> unpublishedDomainEvents = GetUnpublishedDomainEvents();

        int changesSaved = await base.SaveChangesAsync(cancellationToken);

        await PublishDomainEventsIfSuccessful(changesSaved, unpublishedDomainEvents);

        return changesSaved;
    }

    private List<IDomainEvent> GetUnpublishedDomainEvents()
    {
        return ChangeTracker
            .Entries<AggregateRoot<ToDoListId>>()
            .Where(entry => entry.Entity.GetDomainEvents().Count != 0)
            .SelectMany(entry => entry.Entity.GetDomainEvents())
            .ToList();
    }

    private async Task PublishDomainEventsIfSuccessful(int changesSaved, List<IDomainEvent> domainEvents)
    {
        if (changesSaved == NoChanges || _messageBus is null)
            return;

        await PublishDomainEvents(domainEvents);
        ClearDomainEventsFromAggregateRoots();
    }

    private async Task PublishDomainEvents(List<IDomainEvent> domainEvents)
    {
        foreach (IDomainEvent domainEvent in domainEvents)
        {
            await _messageBus!.PublishAsync(domainEvent);
        }
    }

    private void ClearDomainEventsFromAggregateRoots()
    {
        IEnumerable<AggregateRoot<ToDoListId>> aggregateRoots = ChangeTracker
            .Entries<AggregateRoot<ToDoListId>>()
            .Select(entry => entry.Entity);

        foreach (AggregateRoot<ToDoListId> aggregateRoot in aggregateRoots)
        {
            aggregateRoot.ClearDomainEvents();
        }
    }
}
