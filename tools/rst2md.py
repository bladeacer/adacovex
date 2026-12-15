#!/usr/bin/env python3
"""
Convert gnatdoc RST output to Markdown.
Usage: python3 tools/rst2md.py [rst_dir] [output_dir]
"""

import re
import sys
import os
from os.path import join
from typing import Dict, Iterable, List, Optional, Tuple, TypedDict

RST_DIR = sys.argv[1] if len(sys.argv) > 1 else "obj/gnatdoc-rst"
OUT_DIR = sys.argv[2] if len(sys.argv) > 2 else "docs/api-docs"
# When set, drop links to generated test-* and adacovex-test_support pages
# from docs/api-docs/index.md after rendering (the old Makefile did this
# with two GNU sed -i calls).
PRUNE_TEST_PAGES = "--prune-test-pages" in sys.argv

MOJIBAKE_EMDASH = "\u00e2\u0080\u0094"


class ParamDesc(TypedDict):
    params: Dict[str, str]
    returns: str
    desc: str


class SubItem(TypedDict):
    kind: str
    name: str
    signature: str
    description: str
    params: Dict[str, str]
    returns: str
    is_private: bool


Block = Tuple[str, str, str, Dict[str, str], str, str]
TypeMap = Dict[str, Tuple[str, str]]


ELLIPSIS = "\u2026"  # gnatdoc abbreviates long type declarations with U+2026


def fix_text(text: str) -> str:
    text = text.replace(MOJIBAKE_EMDASH, ":")
    return text.replace(ELLIPSIS, "...")


def slug(name: str) -> str:
    return name.lower().replace(".", "-") + ".md"


def parse_title(text: str) -> str:
    m = re.search(r"^(.+?)\n[*]{2,}", text, re.MULTILINE)
    return m.group(1).strip() if m else ""


def parse_description(text: str) -> str:
    """Extract text between the set_package code block and first section heading."""
    m = re.search(
        r'code-block:: ada.*?^\s+package\s+\S+\s*$'
        r'(.*?)'
        r'(?:^-----.+$|\Z)',
        text,
        re.MULTILINE | re.DOTALL
    )
    if m:
        desc = m.group(1).strip()
        desc = re.sub(r'^\s*\*\s*', '- ', desc, flags=re.MULTILINE)
        desc = re.sub(r'\n{3,}', '\n\n', desc)
        return desc
    return ""


def parse_blocks(text: str) -> List[Block]:
    """Split RST text into (kind, name, decl, params, returns) blocks."""
    blocks: List[Block] = []
    lines = text.split("\n")
    i = 0
    while i < len(lines):
        m = re.match(r"^\.\. ada:(type|function|procedure)::\s+(.+)$", lines[i])
        if m:
            kind = m.group(1)
            name = m.group(2).strip()
            decl = ""
            i += 1
            while i < len(lines) and lines[i].strip() and lines[i].startswith(" "):
                stripped = lines[i].strip()
                i += 1
                if re.match(r'^:[\w-]+:', stripped):
                    continue
                if decl:
                    decl += "\n"
                decl += stripped
            params: Dict[str, str] = {}
            returns = ""
            desc = ""
            while i < len(lines):
                pm = re.match(r'^\s+:parameter\s+(\S+):\s*(.*)', lines[i])
                if pm:
                    pname = pm.group(1)
                    pdesc = pm.group(2).strip()
                    i += 1
                    while i < len(lines) and lines[i].strip() and re.match(r'^\s{4,}', lines[i]):
                        if lines[i].strip():
                            pdesc += " " + lines[i].strip()
                        i += 1
                    params[pname] = pdesc
                elif re.match(r'^\s+:returns:\s*(.*)', lines[i]):
                    rm = re.match(r'^\s+:returns:\s*(.*)', lines[i])
                    assert rm is not None
                    returns = rm.group(1).strip()
                    i += 1
                    while i < len(lines) and lines[i].strip() and re.match(r'^\s{4,}', lines[i]):
                        if lines[i].strip():
                            returns += " " + lines[i].strip()
                        i += 1
                elif re.match(r'^\s*\.\. code-block:: ada', lines[i]):
                    i += 1
                    base_indent: Optional[int] = None
                    while i < len(lines):
                        if not lines[i].strip():
                            i += 1
                            continue
                        indent = len(lines[i]) - len(lines[i].lstrip())
                        if base_indent is None:
                            base_indent = indent
                        if indent < base_indent:
                            break
                        stripped = lines[i].strip()
                        if re.match(r'^--', stripped):
                            i += 1
                            continue
                        if decl:
                            decl += "\n"
                        decl += stripped
                        i += 1
                elif re.match(r'^\s*\.\. ada:', lines[i]):
                    break
                elif re.match(r'^----', lines[i]):
                    break
                elif re.match(r'^\S', lines[i]) and not lines[i].startswith(" "):
                    if not desc and kind == "type":
                        desc = lines[i].strip()
                    i += 1
                else:
                    i += 1
            blocks.append((kind, name, decl, params, returns, desc))
        else:
            i += 1
    return blocks


def parse_ada_pkg_desc(lines: List[str]) -> str:
    """Extract package description from Ada spec file header comments."""
    desc_parts: List[str] = []
    for line in lines:
        s = line.strip()
        if re.match(r'--\s*@', s):
            continue
        if s.startswith('--'):
            text = re.sub(r'^--\s*', '', s)
            if text:
                desc_parts.append(text)
        elif not s:
            continue
        else:
            break
    if not desc_parts:
        return ""
    desc = " ".join(desc_parts)
    return re.sub(r'\s+', ' ', desc).strip()


def extract_params_from_decl(decl: str) -> List[str]:
    """Extract parameter names from a subprogram declaration using paren-balance."""
    start = decl.find('(')
    if start == -1:
        return []
    depth = 0
    end = start
    for i, ch in enumerate(decl[start:], start):
        if ch == '(':
            depth += 1
        elif ch == ')':
            depth -= 1
            if depth == 0:
                end = i
                break
    params_part = decl[start + 1:end]
    result: List[str] = []
    for group in params_part.split(';'):
        names_part = group.split(':')[0].strip()
        for name in names_part.split(','):
            name = name.strip()
            if name:
                result.append(name)
    return result


def annotation_key(name: str, param_names: Iterable[str]) -> str:
    param_list = sorted(param_names)
    return name + ":" + ",".join(param_list) if param_list else name


def parse_ada_annotations(
    ads_path: str,
) -> Tuple[str, Dict[str, ParamDesc], bool, List[Tuple[str, str]]]:
    """Parse .ads file for package description and per-subprogram annotations.
    Returns (pkg_desc, annotations, has_private, private_items).
    private_items is a list of (kind, name) tuples for items declared
    in the package's private section."""
    if not os.path.isfile(ads_path):
        return "", {}, False, []
    with open(ads_path) as f:
        lines = f.readlines()
    pkg_desc = parse_ada_pkg_desc(lines)
    annotations: Dict[str, ParamDesc] = {}
    cur: ParamDesc = {"params": {}, "returns": "", "desc": ""}
    in_private = False
    protected_depth = 0
    record_depth = 0
    #  A `type X is` header opens a type body whose terminator is a line
    #  ending in `;`.  It is not a record: an enumeration or array type has
    #  no `end record`, so counting it in record_depth would leave the
    #  counter raised and skip every subprogram that follows it.
    type_body_open = False
    private_items: List[Tuple[str, str]] = []
    #  A wrapped annotation line continues the annotation above it, so it is
    #  never prose of the description.
    last_annotation: Optional[Tuple[str, str]] = None
    for line in lines:
        s = line.strip()
        #  The code part of the line, with any trailing Ada comment removed.
        #  A multi-line enumeration whose last alternative carries a comment
        #  still ends with `;`, so it must close the type body.
        code = re.sub(r'--.*$', '', s).strip()
        if re.match(r'\s*protected\s+type\b', s):
            protected_depth += 1
            continue
        if re.match(r'end\s+\w+\s*;', s) and protected_depth > 0:
            protected_depth -= 1
            continue
        if protected_depth > 0:
            continue

        is_rec_start = re.match(r'^\s*type\s+\w+.*\bis\s+record\b', s)
        is_type_is = re.match(r'^\s*type\s+\w+.*\bis\s*$', s) and 'record' not in s
        if is_rec_start or is_type_is:
            #  A record header or a multi-line type header still carries the
            #  docstring that describes the type, so its block is recorded
            #  before the body lines are skipped.
            tm = re.match(r'type\s+(\w+)', code)
            if tm:
                if in_private:
                    private_items.append(("type", tm.group(1)))
                annotations[annotation_key(tm.group(1), cur["params"].keys())] = cur
                cur = {"params": {}, "returns": "", "desc": ""}
            last_annotation = None
            if is_rec_start:
                record_depth += 1
                continue
            type_body_open = True
            continue
        elif type_body_open:
            if re.match(r'^record\s*$', code):
                type_body_open = False
                record_depth += 1
            elif code.endswith(";"):
                type_body_open = False
            continue
        elif re.match(r'^\s*record\s*$', s) and record_depth > 0:
            continue
        elif re.match(r'^\s*end\s+record\s*;', s) and record_depth > 0:
            record_depth -= 1
            continue
        if record_depth > 0 and not is_rec_start:
            continue

        if re.match(r'^private$', s):
            in_private = True
            continue
        #  A blank line ends a docstring block: annotations belong to the
        #  declaration the block sits against, never to a later one.
        if not s:
            cur = {"params": {}, "returns": "", "desc": ""}
            last_annotation = None
            continue
        pm = re.match(r'--\s*@param\s+(\S+)\s*(.*)', s)
        if pm:
            cur["params"][pm.group(1)] = pm.group(2).strip()
            last_annotation = ("param", pm.group(1))
            continue
        rm = re.match(r'--\s*@return\s*(.*)', s)
        if rm:
            cur["returns"] = rm.group(1).strip()
            last_annotation = ("return", "")
            continue
        if s.startswith("--"):
            #  The prose of the docstring is the description gnatdoc leaves
            #  out of its RST item directives. An annotation line, an HLR
            #  trace tag, and a rule are not prose.
            prose = s[2:].strip()
            if last_annotation is not None:
                kind, name = last_annotation
                if kind == "param":
                    cur["params"][name] = (cur["params"][name] + " " + prose).strip()
                else:
                    cur["returns"] = (cur["returns"] + " " + prose).strip()
            elif prose and not re.match(r'@\w+', prose) \
                    and not re.match(r'HLR-[A-Za-z]+:', prose) \
                    and not re.match(r'-{3,}$', prose):
                cur["desc"] = (cur["desc"] + " " + prose).strip()
            continue
        sm = re.match(
            r'\s*(?:overriding\s+)?(?:procedure\b|function\b|type\b|subtype\b)\s+'
            r'("(?:[^"]|"")+"|\w+)',
            s
        )
        if sm:
            name = sm.group(1)
            kind = sm.group(0).strip().split()[0]
            if in_private:
                private_items.append((kind, name))
            #  A private subprogram is still rendered with its parameter
            #  table, so its annotation block is kept either way.
            key = annotation_key(name, cur["params"].keys())
            annotations[key] = cur
            cur = {"params": {}, "returns": "", "desc": ""}
            last_annotation = None
        elif not s.startswith("--"):
            #  Any other code line (a package header, an aspect clause) ends
            #  the block too, so example tags in a file header never attach
            #  to the first subprogram.
            cur = {"params": {}, "returns": "", "desc": ""}
            last_annotation = None
        elif in_private and re.match(r'\w+\s*:', s):
            var_name = s.split(":")[0].strip()
            if not re.match(r'(end|case|when|others|range|type|subtype)\b', var_name):
                private_items.append(("variable", var_name))
    return pkg_desc, annotations, in_private, private_items


def extract_aspects_from_ads(ads_path: str) -> Dict[str, str]:
    """Second pass over .ads to find with-clauses for all subprograms.
    Returns dict of short_name -> aspect_text."""
    aspects: Dict[str, str] = {}
    if not os.path.isfile(ads_path):
        return aspects
    with open(ads_path) as f:
        lines = f.readlines()
    i = 0
    while i < len(lines):
        s = lines[i].strip()
        sm = re.match(
            r'\s*(?:overriding\s+)?(?:procedure\b|function\b)\s+'
            r'("(?:[^"]|"")+"|\w+)',
            s
        )
        if sm:
            name = sm.group(1)
            parts = [s]
            depth = s.count("(") - s.count(")")
            i += 1
            while i < len(lines):
                ns = lines[i].strip()
                if ns.startswith("--") or not ns:
                    break
                parts.append(ns)
                depth += ns.count("(") - ns.count(")")
                if depth <= 0 and ns.rstrip().endswith(";"):
                    break
                i += 1
            full_decl = " ".join(parts)
            # extract parameter names for unique key
            pnames = extract_params_from_decl(full_decl)
            key = annotation_key(name, pnames)
            wm = re.search(r'\bwith\b\s*(.+?)\s*;', full_decl)
            if wm:
                aspects[key] = "with " + wm.group(1).strip()
        else:
            i += 1
    return aspects


def subprog_short_name(block_name: str) -> str:
    m = re.match(r'(?:procedure|function|type|subtype)\s+'
                 r'("(?:[^"]|"")+"|\w+)', block_name)
    return m.group(1) if m else block_name


def find_ads(pkg_basename: str) -> Optional[str]:
    """Search for a package .ads file under src/ (test packages included)."""
    for root, dirs, files in os.walk("src/"):
        for f in files:
            if f == pkg_basename + ".ads":
                return os.path.join(root, f)
    return None


def package_to_ads_path(pkg_name: str) -> str:
    """Convert CRDT.Lww_Element_Sets -> src/crdt-lww_element_sets.ads.
    For nested packages (e.g. CRDT.Protected.Shared_RGA) walks up the
    hierarchy until it finds an existing file."""
    parts = pkg_name.lower().split(".")
    for i in range(len(parts), 0, -1):
        basename = "-".join(parts[:i])
        candidate = find_ads(basename)
        if candidate:
            return candidate
    basename = "-".join(parts)
    return find_ads(basename) or "src/" + basename + ".ads"


def extract_protected_type_decl(ads_path: str, type_name: str) -> str:
    """Extract full protected type declaration from Ada spec file.
    Returns Ada source text or empty string if not found."""
    if not os.path.isfile(ads_path):
        return ""
    with open(ads_path) as f:
        lines = f.readlines()
    start: Optional[int] = None
    for i, line in enumerate(lines):
        if re.match(rf'\s*protected\s+type\s+{re.escape(type_name)}\b', line):
            start = i
            break
    if start is None:
        return ""
    buf: List[str] = []
    for i in range(start, len(lines)):
        buf.append(lines[i].rstrip())
        if re.match(rf'^\s*end\s+{re.escape(type_name)}\s*;', lines[i]):
            break
    while buf and not buf[-1]:
        buf.pop()
    return "\n".join(buf)


def parse_subitem_from_comment(
    kind: str,
    name: str,
    signature: str,
    comment_lines: List[str],
    is_private: bool,
) -> SubItem:
    desc_lines: List[str] = []
    params: Dict[str, str] = {}
    returns = ""
    for cl in comment_lines:
        pm = re.match(r'--\s*@param\s+(\S+)\s*(.*)', cl)
        if pm:
            params[pm.group(1)] = pm.group(2).strip()
            continue
        rm = re.match(r'--\s*@return\s*(.*)', cl)
        if rm:
            returns = rm.group(1).strip()
            continue
        s = re.sub(r'^--\s*', '', cl)
        if s:
            desc_lines.append(s)
    description = " ".join(desc_lines).strip()
    return {
        "kind": kind,
        "name": name,
        "signature": signature,
        "description": description,
        "params": params,
        "returns": returns,
        "is_private": is_private,
    }


def parse_protected_subitems(
    decl: str,
    type_name: str,
) -> Tuple[str, List[SubItem], str]:
    """Parse protected type Ada declaration into structured sub-items.
    Returns (header_text, items, footer_text) where each item is
    (kind, name, signature, description, params, returns, is_private)."""
    lines = decl.split("\n")
    header_lines: List[str] = []
    i = 0
    found_is = False
    while i < len(lines):
        header_lines.append(lines[i])
        if re.search(r'\bis\s*$', lines[i]):
            found_is = True
            i += 1
            break
        i += 1
    if not found_is:
        return "\n".join(header_lines), [], f"end {type_name};"
    header = "\n".join(header_lines)

    items: List[SubItem] = []
    current_comment: List[str] = []
    in_private = False

    while i < len(lines):
        line = lines[i].rstrip()
        s = line.strip()

        if s == "private":
            in_private = True
            i += 1
            continue
        if re.match(rf'^\s*end\s+{re.escape(type_name)}\s*;', s):
            i += 1
            break
        if not s:
            i += 1
            continue
        if s.startswith("--"):
            current_comment.append(s)
            i += 1
            continue

        sm = re.match(r'\s*(procedure|function|entry)\s+("[^"]+"|\w+)', s)
        if sm:
            kind = sm.group(1)
            name = sm.group(2)
            sig_lines: List[str] = [line]
            depth = line.count("(") - line.count(")")
            i += 1
            while i < len(lines) and depth > 0:
                nl = lines[i].rstrip()
                ns = nl.strip()
                if ns.startswith("--") or not ns or ns == "private" or re.match(rf'^\s*end\s+{re.escape(type_name)}\s*;', ns):
                    break
                sig_lines.append(nl)
                depth += nl.count("(") - nl.count(")")
                if depth <= 0:
                    i += 1
                    break
                i += 1
            signature = "\n".join(sig_lines)
            items.append(parse_subitem_from_comment(kind, name, signature, current_comment, in_private))
            current_comment = []
        else:
            items.append(parse_subitem_from_comment("field", s.split()[0] if s else "", s, current_comment, in_private))
            current_comment = []
            i += 1

    return header, items, f"end {type_name};"


RecordField = Tuple[str, str]
Variant = Tuple[str, List[RecordField]]


def parse_record_subitems(
    decl: str,
    type_name: str,
) -> Tuple[str, List[Tuple[str, str, str]], List[Variant], str]:
    """Parse record Ada declaration, extracting common fields and variant cases.
    Returns (header_text, common_fields, variants, footer_text).
    common_fields is list of (field_name, field_type_str, description)
    variants is list of (when_expr, [(field_name, field_type_str)])."""
    lines = decl.split("\n")
    header_lines: List[str] = []
    i = 0
    while i < len(lines) and "record" not in lines[i]:
        header_lines.append(lines[i])
        i += 1
    if i < len(lines):
        header_lines.append(lines[i])
        i += 1
    header = "\n".join(header_lines)
    common: List[Tuple[str, str, str]] = []
    variants: List[Variant] = []
    current_variant: Optional[Variant] = None
    in_case = False
    while i < len(lines):
        s = lines[i].strip()
        if not s:
            i += 1
            continue
        if re.match(r'^end\s+record\s*;', s) or re.match(rf'^end\s+{re.escape(type_name)}\s*;', s):
            i += 1
            break
        if re.match(r'^case\s+\w+\s+is', s):
            in_case = True
            i += 1
            continue
        if re.match(r'^end\s+case\s*;', s):
            in_case = False
            current_variant = None
            i += 1
            continue
        if in_case:
            m = re.match(r'^when\s+(.+?)\s*=>\s*$', s)
            if m:
                current_variant = (m.group(1).strip(), [])
                variants.append(current_variant)
                i += 1
                continue
            if current_variant and re.match(r'\w+\s*:', s):
                parts = s.split(":")
                ft = parts[1].strip().rstrip(";")
                current_variant[1].append((parts[0].strip(), ft))
                i += 1
                continue
        else:
            m = re.match(r'(\w+)\s*:\s*(.+?);?\s*$', s)
            if m:
                common.append((m.group(1), m.group(2).strip(), ""))
                i += 1
                continue
        i += 1
    return header, common, variants, "end record;"


def render_record_type(
    name: str,
    header: str,
    common: List[Tuple[str, str, str]],
    variants: List[Variant],
    footer: str,
    desc: str,
    type_map: Optional[TypeMap] = None,
) -> List[str]:
    lines: List[str] = []
    lines.append(f"```ada\n{header}\n```\n")
    if desc:
        lines.append(f"> {desc}\n")
    if common:
        lines.append("| Field | Type |")
        lines.append("|-------|------|")
        for fn, ft, _ in common:
            ft_disp = link_type_refs(ft, type_map) if type_map else f"`{ft}`"
            lines.append(f"| `{fn}` | {ft_disp} |")
        lines.append("")
    if variants:
        lines.append("**Variants:**\n")
        for when_expr, fields in variants:
            lines.append(f"- `when {when_expr} =>`\n")
            for fn, ft in fields:
                ft_disp = link_type_refs(ft, type_map) if type_map else ft
                lines.append(f"  ```ada\n  {fn} : {ft_disp}\n  ```\n")
        lines.append("")
    lines.append(f"```ada\n{footer}\n```\n")
    return lines


# Hand-written reference pages shipped alongside the generated package docs.
# `just doc` regenerates only the gnatdoc package pages and the index, so the
# index links these pages instead of the generator re-creating them.
GUIDE_PAGES: List[Tuple[str, str]] = [
    ("Docstring Spec", "adacovex-docstring-spec.md"),
    ("Test Result Formats", "adacovex-test-format.md"),
    ("SPARK Assurance Levels", "adacovex-spark-levels.md"),
    ("DO-178C DAL Levels", "adacovex-dal-levels.md"),
    ("ISO 26262 ASIL Levels", "adacovex-asil-levels.md"),
    ("IEC 62304 Safety Classes", "adacovex-class-levels.md"),
]

# Package -> (label, target) cross-links to the hand-written reference pages,
# rendered as a "See also" line under each package's description. gnatdoc
# mangles markdown links in source comments (it parses them as RST), so the
# links live here in the generator instead of in the .ads docstrings.
PACKAGE_GUIDES: Dict[str, List[Tuple[str, str]]] = {
    "Adacovex.Parsers.Source": [
        ("Docstring Spec", "adacovex-docstring-spec.md"),
        ("Architecture -- Patch System", "../explanation/architecture-verification.md#patch-system"),
    ],
    "Adacovex.Parsers.Tests": [
        ("Test Result Formats", "adacovex-test-format.md"),
    ],
    "Adacovex.Parsers.DO178C": [
        ("DAL Levels", "adacovex-dal-levels.md"),
        ("Docstring Spec -- HLR tags",
         "adacovex-docstring-spec.md#hlr-traceability-tags"),
    ],
    "Adacovex.Compliance.DAL": [
        ("DAL Levels", "adacovex-dal-levels.md"),
        ("Standards", "../reference/standards.md"),
    ],
    "Adacovex.Types": [
        ("Standards", "../reference/standards.md"),
        ("DAL Levels", "adacovex-dal-levels.md"),
    ],
    "Adacovex.Prove": [
        ("Architecture -- toolkit resolution",
         "../explanation/architecture-dependencies.md#gnatprove-toolchain-resolution-prove-subcommand"),
    ],
    "Adacovex.Cache": [
        ("Architecture -- result caching", "../explanation/architecture.md#result-caching"),
    ],
    "Adacovex.Diff": [
        ("VCS support", "../how-to/vcs.md"),
    ],
    "Adacovex.VCS": [
        ("VCS support", "../how-to/vcs.md"),
    ],
    "Adacovex.CPUs": [
        ("Platforms", "../reference/platforms.md"),
    ],
    "Adacovex.Renderers.SBOM": [
        ("SBOM", "../how-to/sbom.md"),
    ],
    "Adacovex.Renderers.HTML": [
        ("Web dashboard", "../how-to/dashboard.md"),
    ],
    "Adacovex.Server.HTTP": [
        ("Web dashboard", "../how-to/dashboard.md"),
    ],
}


def render_index(packages: Dict[str, str]) -> str:
    # The index is regenerated by `just doc`, so the reader guidance lives
    # here rather than in a hand-edited file.  Keep it British English and
    # short; the full STE100 rules live in docs/glossary/ste100/index.md.
    lines = ["# adacovex API Reference", "", "## How to read this reference", ""]
    lines.extend(
        [
            "This reference documents the Ada packages that implement adacovex.",
            "It is generated from the source docstrings by `just doc`.",
            "",
            "- **End users** need the CLI reference, the dashboard guide, and",
            "  the standards pages.  The [CLI reference](../reference/cli-reference.md)",
            "  describes every flag.  The [standards guide](../reference/standards.md)",
            "  explains the compliance levels.",
            "- **Contributors** use this reference together with the",
            "  [contributing guide](",
            "  https://github.com/bladeacer/adacovex/blob/main/CONTRIBUTING.md)",
            "  and the [architecture notes](../explanation/architecture.md).  The",
            "  [docstring spec](adacovex-docstring-spec.md) defines the",
            "  annotation format.",
            "- **Maintainers** read the [proof ledger](../explanation/proof/index.md) for the",
            "  verified-VC history and the [changelogs](../changelogs/index.md)",
            "  for the release history.",
            "",
            "Technical terms follow the controlled glossary in",
            "[STE100 Technical Names](../glossary/ste100/index.md).  All",
            "documentation, including these pages, uses British English and",
            "ASD-STE100 Simplified Technical English.  A word not in the",
            "glossary means the sentence is not yet STE100-clean.",
            "",
        ]
    )
    lines.append("## Guides")
    lines.append("")
    for title, fn in GUIDE_PAGES:
        lines.append(f"- [{title}]({fn})")
    lines.append("")
    lines.append("## Packages")
    lines.append("")
    for title in sorted(packages, key=lambda p: (p.count("."), p.lower())):
        lines.append(f"- [{title}]({packages[title]})")
    lines.append("")
    return "\n".join(lines)


def build_type_map(rst_dir: str) -> TypeMap:
    """Scan RST files and build type_name -> (doc_file, anchor) mapping."""
    tmap: TypeMap = {}
    for fn in os.listdir(rst_dir):
        if not fn.endswith(".rst"):
            continue
        with open(join(rst_dir, fn)) as f:
            text = fix_text(f.read())
        title = parse_title(text)
        if not title:
            continue
        doc_fn = slug(title)
        blocks = parse_blocks(text)
        for kind, name, _, _, _, _ in blocks:
            if kind == "type":
                tn = re.sub(r'^type\s+', '', name).strip()
                anc = "#type-" + tn.lower()
                tmap[tn] = (doc_fn, anc)
    return tmap


def link_type_refs(text: str, type_map: TypeMap) -> str:
    """Replace known Ada type references in text with markdown links."""
    def replace_match(m: re.Match[str]) -> str:
        full = m.group(0)
        if full in type_map:
            fn, anc = type_map[full]
            return f"[`{full}`]({fn}{anc})"
        short = full.split(".")[-1]
        if short in type_map:
            fn, anc = type_map[short]
            return f"[`{full}`]({fn}{anc})"
        return full
    return re.sub(r'\b(?:CRDT\.|Adacovex\.)?[A-Z]\w*(?:\.[A-Z]\w*)+\b', replace_match, text)


def extract_aspect_badges(sig: str) -> List[str]:
    """Check Ada signature for SPARK aspects and return badge strings."""
    badges: List[str] = []
    if re.search(r'\bwith\s+Inline\b', sig, re.IGNORECASE):
        badges.append("[Inline]")
    if re.search(r'\bPre\s*[=][>]', sig):
        badges.append("[Pre]")
    if re.search(r'\bPost\s*[=][>]', sig):
        badges.append("[Post]")
    if re.search(r'\bGlobal\s*[=][>]', sig):
        badges.append("[Global]")
    if re.search(r'\bDepends\s*[=][>]', sig):
        badges.append("[Depends]")
    if re.search(r'\bwith\s+SPARK_Mode\b', sig, re.IGNORECASE):
        badges.append("[SPARK]")
    return badges


def render_structured_type(
    name: str,
    header: str,
    subitems: List[SubItem],
    footer: str,
    desc: str,
    type_map: Optional[TypeMap] = None,
) -> List[str]:
    """Render a type with sub-items (e.g. protected type with operations/state)."""
    lines: List[str] = []
    lines.append(f"```ada\n{header}\n```\n")
    if desc:
        lines.append(f"> {desc}\n")

    public_items = [it for it in subitems if not it["is_private"]]
    private_items = [it for it in subitems if it["is_private"]]

    if public_items:
        lines.append("**Public Operations:**\n")
        for it in public_items:
            kind = it["kind"]
            iname_clean = it["name"].replace('"', '')
            badges = extract_aspect_badges(it["signature"])
            badge_str = " " + " ".join(f"`{b}`" for b in badges) if badges else ""
            lines.append(f"#### {kind} {iname_clean}{badge_str}\n")
            if it["signature"]:
                lines.append(f"```ada\n{it['signature']}\n```\n")
            if it["description"]:
                lines.append(f"{it['description']}\n")
            if it["params"]:
                lines.append("| Parameter | Description |")
                lines.append("|-----------|-------------|")
                for pn, pd in sorted(it["params"].items()):
                    pd_linked = link_type_refs(pd, type_map) if type_map else pd
                    lines.append(f"| `{pn}` | {pd_linked} |")
                lines.append("")
            if it["returns"]:
                r_linked = link_type_refs(it["returns"], type_map) if type_map else it["returns"]
                lines.append(f"**Returns:** {r_linked}\n")

    if private_items:
        lines.append("**Private State:**\n")
        for it in private_items:
            lines.append(f"- `{it['signature']}`")
            if it["description"]:
                lines.append(f"  - {it['description']}")

    lines.append(f"```ada\n{footer}\n```\n")
    return lines


def render_package(
    title: str,
    desc: str,
    blocks: List[Block],
    annotations: Dict[str, ParamDesc],
    has_private: bool,
    private_items: List[Tuple[str, str]],
    ads_path: str,
    type_map: Optional[TypeMap] = None,
    subprog_aspects: Optional[Dict[str, str]] = None,
) -> str:
    lines: List[str] = [f"# {title}", ""]
    if desc:
        lines.append(desc)
        lines.append("")
    see_also: List[Tuple[str, str]] = PACKAGE_GUIDES.get(title, [])
    if see_also:
        joined: str = " | ".join(
            f"[{label}]({target})" for label, target in see_also
        )
        lines.append(f"**See also:** {joined}")
        lines.append("")
    if has_private:
        public_count = len(blocks)
        private_count = len(private_items)
        if public_count == 0:
            lines.append("> **Note:** This package has no public items  --  all items are in the `private` section.")
            lines.append("")
        else:
            lines.append(f"> **Note:** {public_count} public item(s) shown below; {private_count} private internal item(s) are in the `private` section.")
            lines.append("")
    else:
        lines.append("> **Note:** All items in this package are public.")
        lines.append("")

    sections: Dict[str, List[Tuple[str, str, Tuple[Dict[str, str], str], str]]] = {}
    for kind, name, decl, params, returns, desc in blocks:
        sec = {"type": "Types", "function": "Functions", "procedure": "Procedures"}.get(kind, "Other")
        sections.setdefault(sec, []).append((name, decl, (params, returns), desc))

    for sec in ["Types", "Functions", "Procedures"]:
        items = sections.get(sec)
        if not items:
            continue
        lines.append(f"## {sec}\n")
        for name, decl, params_returns, desc in items:
            params, returns = params_returns
            sname = subprog_short_name(name)
            key = annotation_key(sname, params.keys())
            anno = annotations.get(key, {"params": {}, "returns": "", "desc": ""})
            desc = desc or anno.get("desc", "")
            aspect_text = (subprog_aspects or {}).get(key, "")
            badges = extract_aspect_badges(name + " " + aspect_text)
            badge_str = " " + " ".join(f"`{b}`" for b in badges) if badges else ""
            lines.append(f"### {name}{badge_str}\n")
            type_name = re.sub(r'^type\s+', '', name).strip()
            if not decl:
                ads_decl = extract_protected_type_decl(ads_path, type_name)
                if ads_decl:
                    decl = ads_decl
            if decl and re.match(r'\s*protected\s+type\b', decl):
                hdr, subitems, ftr = parse_protected_subitems(decl, type_name)
                lines.extend(render_structured_type(name, hdr, subitems, ftr, desc, type_map))
            elif decl and 'case' in decl and 'record' in decl:
                hdr, common, variants, ftr = parse_record_subitems(decl, type_name)
                lines.extend(render_record_type(name, hdr, common, variants, ftr, desc, type_map))
            else:
                if decl:
                    lines.append(f"```ada\n{decl}\n```\n")
                item_desc = desc or anno.get("desc", "")
                if item_desc:
                    lines.append(f"> {item_desc}\n")
                merged: Dict[str, str] = {}
                for pname in sorted(params):
                    merged[pname] = params[pname] or anno.get("params", {}).get(pname, "")
                if merged:
                    lines.append("| Parameter | Description |")
                    lines.append("|-----------|-------------|")
                    for pname, pdesc in sorted(merged.items()):
                        pd_linked = link_type_refs(pdesc, type_map) if type_map else pdesc
                        lines.append(f"| `{pname}` | {pd_linked} |")
                    lines.append("")
                rdesc = returns or anno.get("returns", "")
                if rdesc:
                    r_linked = link_type_refs(rdesc, type_map) if type_map else rdesc
                    lines.append(f"**Returns:** {r_linked}\n")

    if private_items:
        lines.append("---\n")
        lines.append("## Private Section\n")
        for kind, name in private_items:
            lines.append(f"- **{kind}** `{name}`")
        lines.append("")

    return "\n".join(lines)


def prune_test_pages(index_path: str) -> None:
    """Drop links to generated test-* pages from the api-docs index."""
    with open(index_path, encoding="utf-8") as f:
        lines = f.read().splitlines()
    kept = [ln for ln in lines
            if "](test_" not in ln and "](adacovex-test_support" not in ln]
    if len(kept) == len(lines):
        return
    with open(index_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(kept) + "\n")


def incomplete_items(page: str) -> List[str]:
    """Name every item on a rendered page with a missing description.
    An item is complete when the paragraph under its heading is present,
    and when no parameter table row and no Returns line is empty."""
    problems: List[str] = []
    lines = page.splitlines()
    for i, line in enumerate(lines):
        text = line.strip()
        if re.match(r'^\| `[^`]+` \|\s*\|?\s*$', text):
            problems.append(f"line {i + 1}: empty parameter description")
        if re.match(r'^\*\*Returns:\*\* *$', text):
            problems.append(f"line {i + 1}: empty return description")
        heading = re.match(r'^### (function|procedure|type|subtype) ', line)
        if not heading:
            continue
        j = i + 1
        body: List[str] = []
        while j < len(lines) and not re.match(r'^#{2,3} ', lines[j]):
            body.append(lines[j].strip())
            j += 1
        if not any(b.startswith('>') for b in body):
            problems.append(f"line {i + 1}: {text[4:]} has no description")
    return problems


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)

    files = sorted(f for f in os.listdir(RST_DIR) if f.endswith(".rst"))
    packages: Dict[str, str] = {}
    incomplete: List[str] = []

    type_map = build_type_map(RST_DIR)

    for fname in files:
        with open(join(RST_DIR, fname)) as f:
            text = fix_text(f.read())

        title = parse_title(text)
        if not title:
            continue

        desc = parse_description(text)
        blocks = parse_blocks(text)
        ads_path = package_to_ads_path(title)
        pkg_desc, annotations, has_private, private_items = parse_ada_annotations(ads_path)
        subprog_aspects = extract_aspects_from_ads(ads_path)
        if not desc:
            desc = pkg_desc
        fn = slug(title)
        page = render_package(title, desc, blocks, annotations, has_private,
                              private_items, ads_path, type_map,
                              subprog_aspects)
        with open(join(OUT_DIR, fn), "w", newline="\n") as f:
            f.write(page)
        #  A test page is dropped after conversion, so its omissions are
        #  not the user-facing API: the gate covers the pages that stay.
        if not fn.startswith("test_") and fn != "adacovex-test_support.md":
            for problem in incomplete_items(page):
                incomplete.append(f"{fn}: {problem}")
        packages[title] = fn

    index_path = join(OUT_DIR, "index.md")
    with open(index_path, "w", newline="\n") as f:
        f.write(render_index(packages))
    if PRUNE_TEST_PAGES:
        prune_test_pages(index_path)

    print(f"Wrote {len(packages)} package docs + index to {OUT_DIR}/")
    if incomplete:
        print("API items with an incomplete docstring:", file=sys.stderr)
        for problem in incomplete:
            print(f"  {problem}", file=sys.stderr)
        print("Add a description to each item in the .ads docstring.",
              file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
