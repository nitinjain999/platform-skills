# Bundled Flux repository audit helpers

These scripts are vendored from [fluxcd/agent-skills v0.2.0](https://github.com/fluxcd/agent-skills/tree/9b05787530a3e200a9ac031fc8a477566e0b7adc/skills/gitops-repo-audit/scripts),
commit `9b05787530a3e200a9ac031fc8a477566e0b7adc`, under Apache-2.0.
Copyright 2026 The Flux authors. The license ships beside this file.

`discover.sh` is unchanged. Local changes to the other helpers:

- `validate.sh` retains kustomize's default file-loading restriction, recognizes
  `kustomization.yaml`, `kustomization.yml` and `Kustomization`, and resolves
  relative exclusions against the audit root.
- `check-deprecated.sh` preserves a failing `flux migrate` exit status even when
  its output contains no deprecated-version message, and matches large reports
  without a pipe that can fail early with SIGPIPE.

Install the tools separately before an audit:

- `flux-schema >= 0.10.0`: a standalone binary from the
  [official releases](https://github.com/fluxcd/flux-schema/releases), or an
  already installed Flux schema plugin. Discovery checks the minimum version.
- `kustomize` or `kubectl` for rendering overlays.
- `flux >= 2.9.0` for deprecated-API checks.
- `helm >= 4.0` only if explicitly enabling the validator's `--helm-charts` option.

The helpers run the installed tools. They do not clone or download executable
code. Schema validation may retrieve schema data from the ecosystem catalog,
and kustomize may resolve a repository's remote resources.

The validator leaves kustomize's
[`LoadRestrictionsRootOnly` default](https://kubernetes.io/docs/reference/kubectl/generated/kubectl_kustomize/)
in place.
Generator files and patches outside a kustomization's root fail the build;
the helper does not expose an unrestricted-loading option. This restriction is
not a filesystem sandbox: kustomize can still load other kustomization bases.
Use an isolated environment without local credentials for untrusted repositories.

Run the helpers from the repository you are auditing, with `audit_dir` set to
the absolute path of this folder. In your clone of platform-skills that is
`examples/fluxcd/repo-audit` under the clone's root. A skill that runs the
audit uses `$PLATFORM_SKILLS_HOME/examples/fluxcd/repo-audit`: its "Where the
scripts come from" section sets `PLATFORM_SKILLS_HOME` to the plugin root, to a
rendered skill's own directory, or to your clone.

```bash
# The root of your platform-skills clone: adjust the path. A skill sets this
# variable itself and then uses the same audit_dir line.
PLATFORM_SKILLS_HOME="$HOME/src/platform-skills"
audit_dir="$PLATFORM_SKILLS_HOME/examples/fluxcd/repo-audit"
bash "$audit_dir/scripts/discover.sh" -d .
bash "$audit_dir/scripts/validate.sh" -d .
bash "$audit_dir/scripts/check-deprecated.sh" -d .
```

The validator uses `.fluxschema.yml` when present, otherwise the ecosystem
catalog with SOPS metadata stripped and missing schemas skipped. Review its
skipped-resource count as a coverage gap. Arguments after `--` override
validation settings; see `bash "$audit_dir/scripts/validate.sh" --help`.
For `validate.sh -d <root> -e <directory>`, relative exclusions are resolved
under `<root>`; absolute exclusions are also accepted.

Both standalone and overlay validation failures make the validator fail.
The deprecated-API check fails for deprecated versions and for CLI errors.
The default commands audit files; they do not apply resources to a cluster.
