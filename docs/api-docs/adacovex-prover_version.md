# Adacovex.Prover_Version

The prover version strategy of the ``prove`` subcommand.

A user states how the gnatprove version is chosen, once, instead of
pinning a path by hand:
- ``auto`` (the default) keeps the documented resolution order: the
target manifest declaration first, then a gnatprove on ``$PATH``, then a
cached toolkit, then the platform download;
- ``latest-major`` asks the Alire index for the newest release, whatever
the baseline is;
- ``latest-minor`` asks for the newest release with the baseline's major
version;
- ``latest-patch`` asks for the newest release with the baseline's major
and minor version;
- a pinned version (``16.1.0``, ``=16.1.0``, or a constraint such as
``^16.1.0``, whose operator is stripped) deploys exactly that version.

The baseline a latest strategy measures from is the version the target
manifest declares (``alire-dev.toml`` first, then ``alire.toml``), or, when
the manifest declares no gnatprove, the documented floor ``Min_Supported``.
A strategy or pin is an explicit choice, so it overrides a manifest
declaration; ``auto`` defers to the manifest.

The configured value comes from ``--gnatprove-version``, then
``ADACOVEX_GNATPROVE_VERSION``, then the project ``[prove] gnatprove-version``
key, then the global one.
HLR-PROVE: GNATprove subcommand

> **Note:** All items in this package are public.

## Types

### type Strategy

```ada
type Strategy is
(Auto,
Latest_Major,
Latest_Minor,
Latest_Patch,
Pinned);
```

> How a configured value chooses the prover version.

## Functions

### function Alr_Selector (Value : Standard.String; Base : Standard.String) return Standard.String `[Pre]` `[Global]` `[SPARK]`

> The Alire selector for a configured value: `gnatprove` for the newest release, `gnatprove^<baseline>` for the newest minor-compatible one, `gnatprove~<baseline>` for the newest patch-compatible one, and `gnatprove=<version>` for a pin. Empty for `auto`, which does not resolve through the index.

| Parameter | Description |
|-----------|-------------|
| `Base` | Baseline version `Baseline` returned. |
| `Value` | Configured value as typed. |

**Returns:** The selector `alr show` and `alr get` accept, or "".

### function Bare (Value : Standard.String) return Standard.String `[Pre]` `[Post]` `[Global]` `[SPARK]`

> The largest version whose digits and dots start at the first one in a constraint, so `^16.1.0` and `=16.1.0` both report `16.1.0`. Empty when the value carries no digit.

| Parameter | Description |
|-----------|-------------|
| `Value` | Version or version constraint. |

**Returns:** The bare version, or "".

### function Baseline (Declared : Standard.String) return Standard.String `[Pre]` `[Global]` `[SPARK]`

> The version a latest strategy measures from: the bare manifest version when it declares one, otherwise `Min_Supported`.

| Parameter | Description |
|-----------|-------------|
| `Declared` | Manifest-declared version or constraint ("" if none). |

**Returns:** The baseline version, never empty.

### function Is_Valid (Value : Standard.String) return Standard.Boolean `[Pre]` `[Global]` `[SPARK]`

> Whether a configured value is a strategy token or a version. True for an empty value, `auto`, the three latest tokens, and any value that carries a version number. False for an unknown word, so a typo fails the command line instead of silently choosing `auto`.

| Parameter | Description |
|-----------|-------------|
| `Value` | Configured value as typed. |

**Returns:** True when the value can choose a prover version.

### function Kind (Value : Standard.String) return Adacovex.Prover_Version.Strategy `[Global]` `[SPARK]`

> The strategy a configured value selects. Call it only when `Is_Valid` holds.

| Parameter | Description |
|-----------|-------------|
| `Value` | Configured value as typed. |

**Returns:** The strategy the value selects.

### function Resolved_Version (Show_Output : Standard.String) return Standard.String `[Pre]` `[Global]` `[SPARK]`

> The version in the first line of `alr show <selector>` output, whose shape is `gnatprove=16.2.0: Automatic formal verification ...`. Empty when the line does not name a gnatprove release.

| Parameter | Description |
|-----------|-------------|
| `Show_Output` | The resolver command's output. |

**Returns:** The resolved version, or "".

### function Rule (Value : Standard.String; Base : Standard.String) return Standard.String `[Pre]` `[Global]` `[SPARK]`

> The rule that chose the version, in words: `automatic`, `latest major`, `latest minor of 16.1.0`, `latest patch of 16.1.0`, or `pinned 16.1.0`. The run banner and the SBOM state it beside the version that was used.

| Parameter | Description |
|-----------|-------------|
| `Base` | Baseline version `Baseline` returned. |
| `Value` | Configured value as typed. |

**Returns:** The rule description, or "" for `auto`.

## Procedures

### procedure Read_State (Version : Standard.String; Version_Len : Standard.Natural; Rule : Standard.String; Rule_Len : Standard.Natural)

> Read the record `Write_State` wrote. A missing or unreadable file leaves both lengths zero, so a report states nothing it cannot support.

| Parameter | Description |
|-----------|-------------|
| `Rule` | Buffer that receives the rule description. |
| `Rule_Len` | Length of the rule description, 0 when unknown. |
| `Version` | Buffer that receives the version. |
| `Version_Len` | Length of the version, 0 when unknown. |

### procedure Write_State (Version : Standard.String; Rule : Standard.String)

> Record the prover a run resolved, so the SBOM a later assessment writes states the version that was used and the rule that chose it. The record lives in `<data>/toolkit/prover-state.txt`, one value per line: the version, then the rule.

| Parameter | Description |
|-----------|-------------|
| `Rule` | Rule description that chose it. |
| `Version` | Resolved gnatprove version. |
