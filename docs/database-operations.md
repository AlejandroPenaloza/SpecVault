
# Database Operations

This document defines the recommended procedures and conventions for performing data operations in the SpecVault database. Its purpose is to preserve data integrity, maintain consistency between related tables, and minimize concurrency-related issues.

Unlike the [Database Development Workflow](database-workflow.md), which describes schema development and deployment, this document focuses on operations performed against the existing database structure.

> **Scope:** This initial version focuses on trading card insertion and update operations, including transaction management, derived attributes, trigger interactions, and deadlock prevention. Additional collection types and operational procedures will be documented as the project evolves.

## General principles

Database operations should follow these principles:

- Preserve referential integrity between related tables.
- Perform logically related operations within a single transaction whenever possible.
- Follow a consistent table and row access order.
- Respect database constraints and trigger-managed attributes.
- Avoid redundant or contradictory assignments.
- Roll back incomplete operations when an error occurs.
- Keep transactions as short as reasonably possible.
- Avoid bypassing database integrity mechanisms.

These conventions apply to manual SQL operations, data import scripts, and future application-level database interactions.

## Transaction management

Operations involving multiple related tables should be treated as a single logical unit of work.

A transaction should either complete successfully in its entirety or be rolled back without leaving partially inserted or updated records.

The general transaction structure is:

```sql
BEGIN;

-- perform related database operations

COMMIT;
```

If an operation fails, the transaction must be rolled back:

```sql
ROLLBACK;
```

Application-level implementations should provide equivalent transactional behavior.

Independent API requests must not be assumed to belong to the same database transaction, even when they are executed sequentially by the same application.

## Trading card operations

Trading card records may involve the following tables:

| Table | Responsibility |
| --- | --- |
| `items` | General collectible attributes and item identity. |
| `trading_cards` | Trading card-specific attributes. |
| `card_subjects` | General information about subjects represented on trading cards. |
| `subject_appearances` | Associations between trading cards and their subjects, including card-specific subject attributes. |

The items table acts as the parent table for trading card records.

Operations involving an existing trading card should acquire the corresponding parent item row before modifying or locking its trading card record.

## Autograph attribute consistency

Autograph information for trading cards is represented through two related attributes:

| Attribute | Responsibility |
| --- | --- |
| `items.is_autographed` | General autograph status of a collectible. |
| `trading_cards.autograph_type` | Specific autograph classification of a trading card. |

For trading cards, `trading_cards.autograph_type` is the authoritative attribute.

The corresponding value of `items.is_autographed` is derived from the trading card's autograph classification.

| `trading_cards.autograph_type` | Expected `items.is_autographed` |
| --- | --- |
| `'Not autographed'` | FALSE |
| 'Facsimile' | FALSE |
| Other valid, non-null autograph types | TRUE |
| NULL, if permitted | NULL |

A facsimile autograph is not considered a genuine autograph.

Application code should not independently assign or modify both attributes for trading cards.

### Trigger functions

The database maintains autograph consistency through the following trigger functions:

| Function | Responsibility |
| --- | --- |
| `sync_trading_card_autograph()` | Synchronizes `items.is_autographed` with `trading_cards.autograph_type`. |
| `validate_item_autograph()` | Prevents direct updates to `items.is_autographed` that conflict with an existing trading card's autograph classification. |

The corresponding triggers are:

| Trigger | Table | Event |
| --- | --- | --- |
| `trg_sync_trading_card_autograph` | `trading_cards` | `AFTER INSERT OR UPDATE OF autograph_type` |
| `trg_validate_item_autograph` | `items` | `BEFORE UPDATE OF is_autographed` |

The synchronization function maintains the derived parent attribute, while the validation function protects against contradictory direct modifications.

These mechanisms complement the operational procedures described below. They do not eliminate the need for consistent transaction and locking conventions.

## Procedure: insert a trading card

Trading card insertion should follow a parent-first approach.

### Insertion algorithm

1. Validate and prepare the input data.
2. Begin a transaction.
3. Insert the corresponding record into `items`.
   - Provide the required general collectible attributes.
   - Omit `is_autographed` from the insertion payload.
   - Obtain the item's UUID.
4. Insert the corresponding record into `trading_cards`.
   - Use the UUID of the newly inserted item.
   - Provide the appropriate `autograph_type`.
   - Allow the database trigger to synchronize `items.is_autographed`.
5. Resolve the associated card subjects, when applicable.
   - Reuse existing `card_subjects` records when appropriate.
   - Insert new subject records only when necessary.
6. Insert the corresponding `subject_appearances` records, when applicable.
7. Commit the transaction.
8. Update external import-tracking records only after successful database insertion.

If any database operation fails, roll back the transaction.

### Insertion flow

```mermaid
flowchart TD
    A([Start: Trading card insertion]) --> B["Validate and prepare input data"]
    B --> C["Begin transaction"]
    C --> D["Insert items record"]
    D --> E["Obtain item UUID"]
    E --> F["Insert trading_cards record"]
    F --> G["Database synchronizes autograph status"]
    G --> H{"Associated card subjects?"}

    H -->|Yes| I["Resolve existing or new card_subjects"]
    I --> J["Insert subject_appearances"]
    J --> K["Commit transaction"]

    H -->|No| K

    K --> L["Update external tracking if applicable"]
    L --> M([Insertion completed])

    classDef terminal fill:#334155,color:#fff,stroke:#334155
    classDef operation fill:#ccfbf1,color:#115e59,stroke:#0d9488
    classDef process fill:#e2e8f0,color:#334155,stroke:#94a3b8
    classDef decision fill:#fef3c7,color:#92400e,stroke:#d97706

    class A,M terminal
    class C,D,F,G,I,J,K operation
    class B,E,L process
    class H decision
```

### Illustrative SQL

The following example demonstrates the intended insertion order. It is not a complete insertion statement for every possible trading card.

```sql
BEGIN;

INSERT INTO items (
    id,
    name,
    subcollection
)
VALUES (
    :item_id,
    :item_name,
    'Trading card'
);

INSERT INTO trading_cards (
    item_id,
    topic,
    autograph_type
)
VALUES (
    :item_id,
    :topic,
    :autograph_type
);

-- resolve or insert associated card subjects

-- insert subject appearances, if applicable

COMMIT;
```

The parameters represented by `:parameter_name` are illustrative placeholders and must be supplied using the appropriate database client or application interface.

The insertion of `trading_cards.autograph_type` automatically triggers synchronization of the corresponding parent item's autograph status.

## Procedure: update a trading card

Trading card updates should follow the same parent-first convention used for insertion.

Unlike insertion, the parent item already exists and may be accessed concurrently by other database transactions.

The parent row should therefore be explicitly locked before modifying the associated trading card record.

### Update algorithm

1. Validate and prepare the requested changes.
2. Identify the target item UUID.
3. Begin a transaction.
4. Acquire a row-level lock on the corresponding `items` record using `SELECT ... FOR UPDATE`.
5. Verify that the target item exists.
6. Update general item attributes, if applicable.
   - Do not directly modify `items.is_autographed`.
7. Update trading card-specific attributes, if applicable.
   - Modify `trading_cards.autograph_type` when changing autograph information.
   - Allow the database trigger to synchronize the parent attribute.
8. Update associated card subjects or subject appearances, if applicable.
9. Commit the transaction.

If any operation fails, roll back the transaction.

The parent row should be locked even when the requested changes affect only the trading card-specific attributes.

### Update flow

```mermaid
flowchart TD
    A([Start: Trading card update]) --> B["Validate requested changes"]
    B --> C["Identify item UUID"]
    C --> D["Begin transaction"]
    D --> E["Lock parent items row"]
    E --> F{"Parent item exists?"}

    F -->|No| G["Roll back transaction"]
    G --> H([Update aborted])

    F -->|Yes| I{"General item changes?"}
    I -->|Yes| J["Update items excluding is_autographed"]
    I -->|No| K{"Trading card-specific changes?"}
    J --> K

    K -->|Yes| L["Update trading_cards"]
    L --> M["Synchronize autograph status if applicable"]
    M --> N{"Subject-related changes?"}

    K -->|No| N

    N -->|Yes| O["Update related subject records or appearances"]
    N -->|No| P["Commit transaction"]
    O --> P

    P --> Q([Update completed])

    classDef terminal fill:#334155,color:#fff,stroke:#334155
    classDef operation fill:#ccfbf1,color:#115e59,stroke:#0d9488
    classDef process fill:#e2e8f0,color:#334155,stroke:#94a3b8
    classDef decision fill:#fef3c7,color:#92400e,stroke:#d97706
    classDef error fill:#fee2e2,color:#991b1b,stroke:#dc2626

    class A,Q terminal
    class D,E,J,L,M,O,P operation
    class B,C process
    class F,I,K,N decision
    class G,H error
```

### Illustrative SQL

The following example demonstrates an update involving both general item attributes and trading card-specific autograph information.

```sql
BEGIN;

SELECT id
FROM items
WHERE id = :item_id
FOR UPDATE;

-- Verify that the target item exists before proceeding.

UPDATE items
SET name = :item_name
WHERE id = :item_id;

UPDATE trading_cards
SET autograph_type = :autograph_type
WHERE item_id = :item_id;

COMMIT;
```

The parent item row is locked before the trading card record is modified.

The update to `trading_cards.autograph_type` invokes the synchronization trigger, which updates `items.is_autographed` when necessary.

An update that affects only trading card-specific attributes should still acquire the parent item lock first.

## Concurrency and deadlock prevention

### Potential deadlock scenario

A deadlock may occur when two concurrent transactions acquire locks on related database records in conflicting orders.

For example:

| Transaction A | Transaction B |
| --- | --- |
| Updates a trading_cards row. | Updates the corresponding items row's autograph status. |
| Acquires the trading card row lock. | Acquires the parent item row lock. |
| Synchronization trigger requests the parent item row lock. | Validation trigger requests the trading card row lock. |
| Waits for Transaction B. | Waits for Transaction A. |

Neither transaction can proceed because each is waiting for a lock held by the other.

PostgreSQL detects the deadlock and aborts one of the transactions.

The associated SQLSTATE error code is:

```text
40P01
```

### Lock acquisition convention

To minimize conflicting lock acquisition orders, trading card operations should follow this sequence:

```text
items
    |
    v
trading_cards
    |
    v
card_subjects
    |
    v
subject_appearances
```

This represents the recommended operational access order for transactions involving these tables.

The primary requirement is that the parent items row must be acquired before the corresponding trading_cards row.

Subject-related operations should also follow a consistent access order when they involve shared records.

When a transaction modifies multiple existing items, acquire the required parent item locks in a deterministic order, such as ascending UUID order.

Apply the same principle when acquiring locks on multiple shared subject records.

### Parent-first locking

Explicit parent-first locking ensures that concurrent operations following the same convention compete for the parent item row before acquiring the corresponding trading card row.

A transaction waiting for the parent item lock should not already hold the corresponding trading card row lock.

This reduces the risk of circular dependencies between the autograph synchronization and validation triggers.

### Direct autograph status updates

For trading cards, avoid operations such as:

```sql
UPDATE items
SET is_autographed = TRUE
WHERE id = :item_id;
```

Instead, modify the authoritative trading card attribute within a parent-first transaction:

```sql
BEGIN;

SELECT id
FROM items
WHERE id = :item_id
FOR UPDATE;

UPDATE trading_cards
SET autograph_type = :autograph_type
WHERE item_id = :item_id;

COMMIT;
```

The synchronization trigger is responsible for maintaining the corresponding parent attribute.

The validation trigger remains in place as a database-level safeguard against contradictory direct updates.

### Deadlock handling

Consistent lock acquisition reduces deadlock risk but does not guarantee that deadlocks cannot occur.

Application-level database operations should eventually implement appropriate error handling for transient concurrency failures.

When a deadlock occurs:

1. Roll back the failed transaction.
2. Identify whether the failure is eligible for retry.
3. Retry the complete logical transaction rather than only its final SQL statement.
4. Limit the number of retry attempts.
5. Record or report the failure if the operation cannot be completed.

Retries should not be used to conceal recurring problems caused by inconsistent transaction or locking conventions.

## Application and import pipeline integration

The procedures defined in this document are independent of the programming language or database client used to implement them.

They should be followed by:

- Python data import scripts.
- Manual SQL operations.
- Future Flutter application database interactions.
- Database functions and other automated data operations.

Input preparation and validation should occur before opening a transaction whenever possible.

External operations, such as reading CSV files or updating Google Sheets, should generally occur outside the database transaction to avoid unnecessarily extending lock durations.

External import-tracking flags should be updated only after successful database completion.

If an external tracking update fails after the database transaction commits, reconcile the tracking state using the database records rather than blindly repeating the insertion.

### Future transactional database functions

As the application and import pipeline mature, frequently used multi-table operations may be centralized into PostgreSQL functions exposed through Supabase RPC.

Potential operations include:

- Trading card insertion.
- Trading card updates.
- Trading card deletion.
- Batch collection-data imports.

Such functions should encapsulate the required operation order, transaction boundaries, input validation, and integrity conventions.

A single RPC invocation can execute related database operations within the same database transaction, avoiding the partial-completion risks associated with independent API requests.

This approach is planned for future development and is not assumed to be implemented by the current database interface.

## Operational conventions

- Insert parent records before dependent records.
- Lock existing parent item rows before modifying their trading card records.
- Maintain a consistent lock acquisition order across database operations.
- Treat `trading_cards.autograph_type` as the authoritative trading card autograph attribute.
- Allow database triggers to maintain derived autograph information.
- Do not disable integrity triggers to simplify routine data operations.
- Reuse existing subject records when appropriate.
- Avoid unnecessarily long-running transactions.
- Commit external import-tracking changes only after successful database operations.
- Investigate recurring concurrency failures rather than relying exclusively on retries.
- Update this document when new operational requirements or database relationships are introduced.


## Related documentation

- [Project README](../README.md)
- [Database Development Workflow](database-workflow.md)
- [Database Schema (DBML)](schema.dbml)
- [Database Schema Diagram](schema_diagram.svg)
