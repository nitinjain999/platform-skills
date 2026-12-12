---
name: document
description: "Generate and validate code documentation: docstrings, JSDoc, OpenAPI specs, docs sites and developer guides. Use when asked to add docstrings, write or lint an openapi.yaml, set up MkDocs, TypeDoc or Docusaurus, or write a getting started guide. Not for animated diagrams: use awesome-docs for that."
argument-hint: "[docstrings|openapi|site|guide] [language/framework] [path or description]"
title: "Document Command"
sidebar_label: "document"
custom_edit_url: null
---

Generate or improve technical documentation for a codebase or API.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies and ask only for what it leaves out. However the skill was started, ask before each step that commits, pushes, posts to a pull request or issue, deletes something, or changes a cluster, a host, a cloud account or agent settings.

If a step in this skill proves wrong or out of date (a removed flag, a renamed field, a broken link, a case it does not cover), say so, carry on with the corrected step, and offer once to report it. Draft an issue for `nitinjain999/platform-skills` titled `[<this skill>] <what is wrong>` with the step as written, what happened, what worked instead and the plugin version if known, and leave out every name, path, account ID, hostname and secret from the user's project. Show the draft and say that the issue is public and is posted from the user's own GitHub account. Create it with `gh issue create --repo nitinjain999/platform-skills` only after the user says yes; otherwise give them the draft and https://github.com/nitinjain999/platform-skills/issues/new/choose to file it themselves.

## Mode: docstrings

Add or improve inline documentation for functions, classes, and modules.

Steps:
1. Ask for: language, preferred style (Google / NumPy / Sphinx for Python; JSDoc for TypeScript/JavaScript)
2. Identify all public functions and classes missing documentation
3. For each, document: purpose, all parameters with types, return value, exceptions raised, and at least one example
4. Validate examples compile and run:
   - Python: `python -m doctest file.py` or `pytest --doctest-modules`
   - TypeScript: `tsc --noEmit`
5. Generate coverage report (Python): if `interrogate` is installed (`interrogate --version`), run `interrogate --fail-under=80 src/`; if it is not, say so and link its install page (https://interrogate.readthedocs.io/en/latest/#installation) instead of installing it. TypeScript has no coverage command here: report the documented and undocumented public symbols counted in step 2

Rules:
- Do NOT document obvious getters/setters verbosely
- Do NOT repeat the function signature in prose
- Do NOT document private/internal methods unless they have complex invariants

Reference: `references/documentation.md` → Python Docstrings, TypeScript JSDoc

## Mode: openapi

Generate or improve an OpenAPI 3.1 specification for a REST API, or an OpenAPI 3.2 one when the API needs it (see "OpenAPI 3.2" below).

Steps:
1. Ask for: framework (FastAPI / Django / NestJS / Express / raw spec), existing routes or codebase to analyse
2. Map all endpoints: method, path, request body schema, response schemas per status code
3. Extract shared schemas into `components/schemas`
4. Extract shared responses (400, 401, 404, 500) into `components/responses`
5. Add `operationId` for every operation
6. Add security scheme and apply globally or per-operation
7. Validate: if Redocly CLI is installed (`redocly --version`), run `redocly lint openapi.yaml`; if it is not, say so and link its install page (https://redocly.com/docs/cli/installation) instead of fetching it with a package runner
8. Generate HTML preview, under the same check: `redocly build-docs openapi.yaml`

For FastAPI: document with Pydantic model `Field(description=...)` and docstrings on route functions — auto-generates `/docs`.
For NestJS: use `@ApiProperty`, `@ApiOperation`, `@ApiResponse` decorators.

### OpenAPI 3.2

Target 3.1 unless the API needs one of the features below. For those, offer OpenAPI 3.2 (3.2.0 was released on 2025-09-19; the current patch release is 3.2.1) and ask first, because every consumer of the file (SDK generator, gateway, mock server, docs renderer) must read 3.2 too.

| The API has | What 3.2 adds for it |
|---|---|
| A stream of items: server-sent events, JSON Lines, JSON text sequences | A sequential media type such as `text/event-stream`, `application/jsonl` or `application/json-seq`, with `itemSchema` describing one item |
| A safe request that carries a body (the HTTP `QUERY` method) | A `query` operation on the path item, beside `get` and `post` |
| Another HTTP method, such as `COPY` or `LINK` | An entry under `additionalOperations` on the path item, keyed by the method in capitals |
| The whole query string parsed as one value | A parameter with `in: querystring` and a `content` entry |
| Nested or grouped tags in the docs navigation | `parent`, `kind` and `summary` on the tag |
| OAuth 2.0 device authorization | A `deviceAuthorization` flow with `deviceAuthorizationUrl` |
| A security scheme being phased out | `deprecated: true` on the security scheme |
| XML payloads | `nodeType` on the `xml` object; `attribute: true` and `wrapped: true` are deprecated in its favour |

Steps:
1. Set `openapi: "3.2.1"` and add only the fields the API needs from the table. Patch releases change wording only, and tools pick the feature set from the `3.2` part
2. Validate as in step 7: Redocly CLI 2.x checks OpenAPI 3.2 with the same `redocly lint openapi.yaml`, and `redocly build-docs` renders it
3. List the consumers of the file and tell the user to confirm each one reads 3.2 before the 3.1 file is replaced. Do not downgrade a 3.2 file to 3.1 without asking: the fields above have no 3.1 equivalent

Reference: `references/documentation.md` → OpenAPI 3.1, OpenAPI 3.2 additions, FastAPI, NestJS

## Mode: site

Set up a documentation site for a project.

Steps:
1. Ask for: project type (Python library / TypeScript SDK / REST API / platform runbook)
2. Recommend appropriate generator:
   - Python projects → MkDocs + mkdocstrings + Material theme for an existing site; for a new site, or when asked what replaces Material, follow "Material for MkDocs end of life" below
   - TypeScript projects → TypeDoc + typedoc-material-theme
   - API portals → Redocly or Stoplight
   - General docs → Docusaurus
3. Generate site configuration file
4. Define nav structure: Getting Started, API Reference, Guides, Changelog
5. Wire docstring auto-generation from source code
6. Add search plugin
7. Provide `serve` and `build` commands

### Material for MkDocs end of life

Material for MkDocs reaches end of life on 2027-05-05; critical fixes and security updates continue until then (https://github.com/squidfunk/mkdocs-material). Its maintainers name Zensical (https://zensical.org) as the successor. Zensical reads an existing `mkdocs.yml`, so the same project builds with either tool. Follow these steps when the repository has a `mkdocs.yml` with `theme.name: material`, or when a Python project asks for a new docs site:

1. Say the date and ask whether to evaluate Zensical. Leave the production MkDocs build and its CI job unchanged during the evaluation
2. Check for the tool (`command -v zensical`). If it is missing, say so and link its install page (https://zensical.org/docs/get-started/) instead of installing it
3. Existing site: run `zensical build --strict` in the project root. It reads `mkdocs.yml` and writes to `site_dir` (default `site/`). Preview with `zensical serve` on `localhost:8000`, then compare representative pages, navigation, search and customizations with the MkDocs build
4. Report what in `mkdocs.yml` blocks a switch:
   - a `hooks:` key: not yet supported
   - the `gen-files` plugin: not supported. The Zensical docs point to `autoapi` or `api-autonav`, or to running the generation script outside the build
   - `mkdocstrings`: supported natively since Zensical 0.0.11. The `mkdocstrings-python` handler is a separate package the user installs
   - template overrides: Zensical renders with MiniJinja, which cannot call arbitrary Python functions
   - the CLI flags `--theme`, `--use-directory-urls` and `--site-dir`, and the `gh-deploy` command, in scripts or CI: not available. Set `theme.variant`, `use_directory_urls` and `site_dir` in the config instead
5. To keep the Material for MkDocs appearance, add `variant: classic` under `theme:`
6. New site: `zensical new .` creates `docs/index.md`, `docs/markdown.md`, `zensical.toml` and `.github/workflows/docs.yml`. Show that list and ask before running it, because it adds a workflow file
7. Switch local and CI commands from `mkdocs` to `zensical` only after the user confirms the comparison. `mkdocs.yml` can stay: moving to `zensical.toml` is not required

Zensical is pre-1.0 (0.1.6 in December 2026). Say so. If a build produces unexpected output, run `zensical build --clean`, which clears the build cache first.

Reference: `references/documentation.md` → Documentation Sites, Zensical

## Mode: guide

Write a getting started guide or tutorial.

Structure every guide as:
1. **Prerequisites** — exact versions, accounts, or permissions needed
2. **Installation** — copy-paste commands, not prose descriptions
3. **Quick start** — the simplest working example (< 10 lines)
4. **Next steps** — links to deeper topics

Rules:
- All code examples must be tested and runnable
- Use realistic values, not `<YOUR_VALUE>` placeholders where avoidable
- One concept per section — do not combine installation with configuration
- Include expected output for each command

Reference: `references/documentation.md` → Getting Started Guide Structure

## Corner cases

- **Silent doctest.** See: `python -m doctest file.py` prints nothing. Why: doctest is silent when every example passes, and equally silent when the file holds no examples. Check: `python -m doctest -v file.py` prints a summary such as `0 tests in 2 items.` Do: report the number of examples that ran, never "passed" on its own.
- **JSDoc examples are not compiled.** See: `tsc --noEmit` passes although an `@example` block is wrong. Why: the example is text inside a comment, and the compiler checks the code around it, not the comment. Check: break an example on purpose and run `tsc --noEmit` again; it still passes. Do: say that TypeScript examples were read but not executed, and move the ones that matter into a test file.
- **Coverage lower than expected (interrogate 1.7.0).** See: `interrogate --fail-under=80 src/` fails on a well-documented package. Why: `__init__` methods and `__init__.py` modules count as undocumented by default (`--ignore-init-method` and `--ignore-init-module` both default to false). Check: `interrogate -vv src/` prints the detailed coverage, one line per item with its status. Do: agree with the user what to leave out, then pass `-i` or `-I`. Do not lower `--fail-under` to make the check pass.
- **The framework emits OpenAPI 3.0.** See: the generated file starts with `openapi: 3.0.0` while this mode targets 3.1. Why: `@nestjs/swagger` (12.1.3) builds on a `3.0.0` document unless `setOpenAPIVersion()` is called, and FastAPI emits 3.1.0 only from 0.99.0. Changing the version string alone leaves 3.0 keywords behind: 3.1 removed `nullable` (use `null` as a type value) and no longer accepts a boolean `exclusiveMinimum` or `exclusiveMaximum`. Check: `grep -n 'nullable:\|exclusiveM' openapi.yaml`. Do: convert those keywords when moving to 3.1, or keep the version the framework emits and say so.
- **A standard method under `additionalOperations` (OpenAPI 3.2).** See: `POST` or `HEAD` listed under `additionalOperations`. Why: that map must not contain a method that has its own field: `get`, `put`, `post`, `delete`, `options`, `head`, `patch`, `trace` or `query`. Check: compare the keys under `additionalOperations` with that list. Do: move the operation to its own field on the path item.
- **Two site builders, one output directory.** See: after building with MkDocs and Zensical, only one result is left to compare. Why: both write to `site/` by default, and Zensical has no `--site-dir` flag. Check: `ls -ld site/` shows one directory with the time of the last build. Do: build the MkDocs copy elsewhere first with `mkdocs build --site-dir site-mkdocs`, then run `zensical build` and compare the two directories.
