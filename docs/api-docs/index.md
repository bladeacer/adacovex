# adacovex API Reference

## How to read this reference

This reference documents the Ada packages that implement adacovex.
It is generated from the source docstrings by `just doc`.

- **End users** need the CLI reference, the dashboard guide, and
  the standards pages.  The [CLI reference](../reference/cli-reference.md)
  describes every flag.  The [standards guide](../reference/standards.md)
  explains the compliance levels.
- **Contributors** use this reference together with the
  [contributing guide](
  https://github.com/bladeacer/adacovex/blob/main/CONTRIBUTING.md)
  and the [architecture notes](../explanation/architecture.md).  The
  [docstring spec](adacovex-docstring-spec.md) defines the
  annotation format.
- **Maintainers** read the [proof ledger](../explanation/proof/index.md) for the
  verified-VC history and the [changelogs](../changelogs/index.md)
  for the release history.

Technical terms follow the controlled glossary in
[STE100 Technical Names](../glossary/ste100/index.md).  All
documentation, including these pages, uses British English and
ASD-STE100 Simplified Technical English.  A word not in the
glossary means the sentence is not yet STE100-clean.

## Guides

- [Docstring Spec](adacovex-docstring-spec.md)
- [Test Result Formats](adacovex-test-format.md)
- [SPARK Assurance Levels](adacovex-spark-levels.md)
- [DO-178C DAL Levels](adacovex-dal-levels.md)
- [ISO 26262 ASIL Levels](adacovex-asil-levels.md)
- [IEC 62304 Safety Classes](adacovex-class-levels.md)

## Packages

- [Adacovex](adacovex.md)
- [Adacovex_ANSI_Tests](adacovex_ansi_tests.md)
- [Adacovex_Cache_Tests](adacovex_cache_tests.md)
- [Adacovex_Completion_Tests](adacovex_completion_tests.md)
- [Adacovex_Complexity_Tests](adacovex_complexity_tests.md)
- [Adacovex_Config_Tests](adacovex_config_tests.md)
- [Adacovex_CPUs_Tests](adacovex_cpus_tests.md)
- [Adacovex_DAL_Tests](adacovex_dal_tests.md)
- [Adacovex_Diff_Tests](adacovex_diff_tests.md)
- [Adacovex_Dir_Cache_Tests](adacovex_dir_cache_tests.md)
- [Adacovex_Do178C_Tests](adacovex_do178c_tests.md)
- [Adacovex_Install_Tests](adacovex_install_tests.md)
- [Adacovex_IR_Tests](adacovex_ir_tests.md)
- [Adacovex_Man_Tests](adacovex_man_tests.md)
- [Adacovex_Opt_Outs_Tests](adacovex_opt_outs_tests.md)
- [Adacovex_Paths_Tests](adacovex_paths_tests.md)
- [Adacovex_Prove_Patch_Tests](adacovex_prove_patch_tests.md)
- [Adacovex_Prove_Runner_Tests](adacovex_prove_runner_tests.md)
- [Adacovex_Prove_Tests](adacovex_prove_tests.md)
- [Adacovex_Renderer_SVG_Tests](adacovex_renderer_svg_tests.md)
- [Adacovex_Renderer_Tests](adacovex_renderer_tests.md)
- [Adacovex_SBOM_Tests](adacovex_sbom_tests.md)
- [Adacovex_Scanner_Tests](adacovex_scanner_tests.md)
- [Adacovex_Server_Tests](adacovex_server_tests.md)
- [Adacovex_Spark_Coverage_Tests](adacovex_spark_coverage_tests.md)
- [Adacovex_Test_Support_Tests](adacovex_test_support_tests.md)
- [Adacovex_TestParser_Tests](adacovex_testparser_tests.md)
- [Adacovex_Tldr_Tests](adacovex_tldr_tests.md)
- [Adacovex_Types_Tests](adacovex_types_tests.md)
- [Adacovex_TZ_ANSI_Tests](adacovex_tz_ansi_tests.md)
- [Adacovex_VCS_Tests](adacovex_vcs_tests.md)
- [Adacovex_Version_Info](adacovex_version_info.md)
- [Adacovex.Ansi](adacovex-ansi.md)
- [Adacovex.Cache](adacovex-cache.md)
- [Adacovex.Cli_Help](adacovex-cli_help.md)
- [Adacovex.Completion](adacovex-completion.md)
- [Adacovex.Complexity](adacovex-complexity.md)
- [Adacovex.Compliance](adacovex-compliance.md)
- [Adacovex.Config](adacovex-config.md)
- [Adacovex.Core](adacovex-core.md)
- [Adacovex.CPUs](adacovex-cpus.md)
- [Adacovex.Dashboard_Template](adacovex-dashboard_template.md)
- [Adacovex.Diff](adacovex-diff.md)
- [Adacovex.Dir_Cache](adacovex-dir_cache.md)
- [Adacovex.Docs_Template](adacovex-docs_template.md)
- [Adacovex.Gitignore](adacovex-gitignore.md)
- [Adacovex.Install](adacovex-install.md)
- [Adacovex.IR_Bounds](adacovex-ir_bounds.md)
- [Adacovex.IR_Synthesiser](adacovex-ir_synthesiser.md)
- [Adacovex.Opt_Outs](adacovex-opt_outs.md)
- [Adacovex.Parsers](adacovex-parsers.md)
- [Adacovex.Paths](adacovex-paths.md)
- [Adacovex.Progress](adacovex-progress.md)
- [Adacovex.Prove](adacovex-prove.md)
- [Adacovex.Prove_Fix](adacovex-prove_fix.md)
- [Adacovex.Prove_Output](adacovex-prove_output.md)
- [Adacovex.Prove_Patch](adacovex-prove_patch.md)
- [Adacovex.Prove_Units](adacovex-prove_units.md)
- [Adacovex.Prover_Version](adacovex-prover_version.md)
- [Adacovex.Renderers](adacovex-renderers.md)
- [Adacovex.Server](adacovex-server.md)
- [Adacovex.Spark_Coverage](adacovex-spark_coverage.md)
- [Adacovex.Target_Profiles](adacovex-target_profiles.md)
- [Adacovex.Timezones](adacovex-timezones.md)
- [Adacovex.Tldr_Template](adacovex-tldr_template.md)
- [Adacovex.Types](adacovex-types.md)
- [Adacovex.VCS](adacovex-vcs.md)
- [Adacovex.Cache.Serialization](adacovex-cache-serialization.md)
- [Adacovex.Compliance.DAL](adacovex-compliance-dal.md)
- [Adacovex.Config.Testing](adacovex-config-testing.md)
- [Adacovex.Parsers.DO178C](adacovex-parsers-do178c.md)
- [Adacovex.Parsers.GNATprove](adacovex-parsers-gnatprove.md)
- [Adacovex.Parsers.Manifest](adacovex-parsers-manifest.md)
- [Adacovex.Parsers.Source](adacovex-parsers-source.md)
- [Adacovex.Parsers.Tests](adacovex-parsers-tests.md)
- [Adacovex.Renderers.ANSI](adacovex-renderers-ansi.md)
- [Adacovex.Renderers.HTML](adacovex-renderers-html.md)
- [Adacovex.Renderers.Man](adacovex-renderers-man.md)
- [Adacovex.Renderers.Markdown](adacovex-renderers-markdown.md)
- [Adacovex.Renderers.SBOM](adacovex-renderers-sbom.md)
- [Adacovex.Renderers.SVG](adacovex-renderers-svg.md)
- [Adacovex.Renderers.Tldr](adacovex-renderers-tldr.md)
- [Adacovex.Server.HTTP](adacovex-server-http.md)
- [Adacovex.Server.Router](adacovex-server-router.md)
- [Adacovex.Types.Implementation](adacovex-types-implementation.md)
