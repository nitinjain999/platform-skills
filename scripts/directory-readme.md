<!-- title -->

<!-- description -->

This is one of six plugins that split the platform-skills handbook by domain for the Claude plugin directory.

## How it works

The plugin is skills and the reference guides they read. It ships no hooks, no MCP servers, no agents and no scripts, and it starts no background process. Installing it changes no Claude Code setting. A skill acts only when you run it: it reads your repository, runs the CLIs you already use and, where the workflow is a generator, writes the files you asked for in your project.

- **Slash commands.** Each command below is an interactive workflow: it asks a few questions, then diagnoses, generates or reviews.
- **Reference guides.** `references/` holds the guides the skills read. A guide or example the plugin does not carry is linked to its page in the source repository.

## What it runs, sends and fetches

- **Commands go through Claude Code's Bash tool**, so your permission settings apply to each one. Skills run the CLIs you already use, such as `kubectl`, `helm`, `flux`, `terraform`, `gh`, `aws` and `az`, against the context, profile or account you have selected.
- **Authentication uses the session you already have.** CLIs use their configured profile or login. Skills do not read credential files, print secret values or extract tokens from your machine. Where an example needs a key, it shows a placeholder such as `YOUR_API_KEY`.
- **Scripts are never downloaded.** A few workflows copy or run a script from the source repository. The plugin does not ship those scripts: the skill asks for the path of your own clone of the repository and stops if you have none.
- **Tools are installed by you.** Where a workflow needs a tool, the skill checks for it and links to that tool's own install instructions.
- **Some steps name a command of the full plugin.** A command whose prefix is `platform-skills`, not this plugin's name, belongs to a skill only the full plugin carries. Without the full plugin, skip that step. Those skills are:
<!-- excluded -->
- **Pull request comments are posted only when you run the workflow**, with `gh`, as the account you are signed in with.

## Configuration

All settings are optional and none is secret: the GitOps engine (`flux`, `argocd` or `none`), the primary cloud, your AWS CLI profile naming pattern, the tag keys every resource must carry, and your GitHub organisation. Skills use them to choose defaults for examples and printed commands. Do not put a secret in these settings.

## Commands

<!-- commands -->

## The other plugins

<!-- siblings -->

The full handbook as one plugin, with its scripts, examples and the cross-domain router skill, installs from the project's own marketplace. See the source repository for instructions.

## Source and license

Source, issues and release notes are at https://github.com/nitinjain999/platform-skills. The plugin is licensed under Apache-2.0; see `LICENSE` and `NOTICE`.
