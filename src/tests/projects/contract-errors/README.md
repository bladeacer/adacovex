# Contract-error fixtures

One family per kind of contract a writer gets wrong. Every case is a
standalone Alire crate pair: a **broken** variant that carries the mistake and
a **fixed** counterpart that proves.

| Family | Cases | Contracts it covers |
|--------|-------|---------------------|
| [Flow analysis](flow/README.md) | 1 | Contracts the flow analysis checks, where an object is read before it is written. |
| [Arithmetic and ranges](arithmetic/README.md) | 3 | Checks that follow the arithmetic in a body: an overflow, a divisor that can be zero, and a value outside its range. |
| [Loops](loops/README.md) | 3 | Checks that a loop carries: the invariant a postcondition needs, the invariant the first iteration must hold, and the variant that proves termination. |
| [Arrays and access types](arrays/README.md) | 3 | Checks on an index, an access value, and two names that alias one object. |
| [Discriminants and predicates](records/README.md) | 2 | Checks on a record discriminant and on a type predicate. |
| [Preconditions](preconditions/README.md) | 2 | Checks on a precondition: a caller that cannot establish it, and a misspelled name inside one. |
| [Postconditions and assertions](postconditions/README.md) | 3 | Checks on a postcondition, an assertion in a body, and a misspelled attribute inside one. |
| [Ghost code](ghost_code/README.md) | 1 | Checks on a ghost lemma and the proof it carries. |
| [Type conversions](types/README.md) | 1 | Checks on a conversion between two subtypes. |
| [Floating point](floating_point/README.md) | 1 | Checks on floating-point arithmetic. |
| [Modular types](modular_types/README.md) | 1 | Checks on a modular type and its wraparound arithmetic. |
| [Statements and calls](statements/README.md) | 3 | Call-shape warnings: an assigned value nothing reads, a statement with no effect, and a statement nothing reaches. |

`tools/gen-contract-fixtures.py` writes every tree from `fixtures.toml`, so a
new kind is one row, not a project.
