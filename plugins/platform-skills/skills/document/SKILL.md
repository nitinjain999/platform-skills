---
name: document
description: "Generate and validate code documentation: docstrings, JSDoc, OpenAPI specs, docs sites and developer guides. Use when asked to add docstrings, write or lint an openapi.yaml, set up MkDocs, TypeDoc or Docusaurus, or write a getting started guide. Not for animated diagrams: use awesome-docs for that."
argument-hint: "[docstrings|openapi|site|guide] [language/framework] [path or description]"
title: "Document Command"
sidebar_label: "document"
custom_edit_url: null
---

Generate or improve technical documentation for a codebase or API.

When this skill loads from a plain-language request instead of the typed command, treat that request as the input: pick the mode it implies, ask only for what it leaves out, and ask before the first step that commits, pushes, posts to a pull request or issue, or changes a cluster, a cloud account or agent settings.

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

Generate or improve an OpenAPI 3.1 specification for a REST API.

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

Reference: `references/documentation.md` → OpenAPI 3.1, FastAPI, NestJS

## Mode: site

Set up a documentation site for a project.

Steps:
1. Ask for: project type (Python library / TypeScript SDK / REST API / platform runbook)
2. Recommend appropriate generator:
   - Python projects → MkDocs + mkdocstrings + Material theme
   - TypeScript projects → TypeDoc + typedoc-material-theme
   - API portals → Redocly or Stoplight
   - General docs → Docusaurus
3. Generate site configuration file
4. Define nav structure: Getting Started, API Reference, Guides, Changelog
5. Wire docstring auto-generation from source code
6. Add search plugin
7. Provide `serve` and `build` commands

Reference: `references/documentation.md` → Documentation Sites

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
