# Sketch Agent Bridge

Sketch Agent Bridge is a Sketch 88.1 plugin and a local MCP server that let AI agents read designs from the open Sketch document and edit it.

## Layout

- `plugin/sketch-agent-bridge.sketchplugin/` is the Sketch plugin, written in plain CommonJS that Sketch runs in JavaScriptCore with `require('sketch')`. There is no build step, so it cannot import npm packages.
- `server/src/` is the MCP server in TypeScript. esbuild bundles it to `server/dist/server.js`, which the host runs with its own Node because the server calls the host's `sketchtool`.
- `server/test/` holds `node:test` tests.
- `docs/protocol.md` describes every op the plugin handles and the reply format. Update it whenever an op or tool changes.

## How a request flows

1. The server makes `~/.sketch-agent-bridge/requests/<uuid>/` and writes the op, its args, and the allowed asset folders to `request.json` in it.
2. The server runs `/Applications/Sketch.app/Contents/MacOS/sketchtool run <plugin> bridge --context='{"requestDir":"<dir>"}' --without-activating` with `execFile`, never through a shell.
3. The plugin does the op and writes `reply.json` and any exports into that folder.
4. The server reads the reply and returns it to the agent. At the start of each request, the server deletes request folders older than 24 hours, and photo folders and inbox items older than 7 days.

The plugin refuses any `requestDir` outside `~/.sketch-agent-bridge/`. Write ops refuse unsaved documents, and the server backs up the `.sketch` file before the first write in a session.

## Accessing pnpm / npm / node

No package manager that manages JavaScript dependencies should ever be run on the local host machine. Always create a Dockerfile for any given project and tooling that is needed for that project, and initialize and execute PNPM, NPM, YARN, or any package manager tooling inside that container. This is done to keep the host machine safe.

These commands all run through Docker. Only `pnpm install` uses the `dev` service, which has network access. The `offline` and `format` services have no network, so a build, test, or format step cannot download or send anything. All three run as the `node` user with every Linux capability dropped, a read-only root filesystem, and a limit of 512 processes. `offline` mounts the repository read-only except for `server/dist/`, so lint, typecheck, and test cannot change source files. `dev` and `format` can write to the repository except for `.git/`, `.githooks/`, `.github/`, and `.claude/`, which are mounted read-only because git and Claude Code on the host and CI on GitHub run what is in them.

- `docker compose run --rm dev pnpm install`
- `docker compose run --rm offline pnpm build`
- `docker compose run --rm offline pnpm test`
- `docker compose run --rm offline pnpm lint`
- `docker compose run --rm offline pnpm check`, which runs lint, typecheck, and test
- `docker compose run --rm format pnpm format`
- `docker run --rm -v "$PWD:/repo:ro" zricethezav/gitleaks:v8.30.1@sha256:c00b6bd0aeb3071cbcb79009cb16a60dd9e0a7c60e2be9ab65d25e6bc8abbb7f git /repo`

`.githooks/pre-commit` runs gitleaks on the staged changes and blocks the commit if it finds a secret or if Docker is not running. Git uses it after `git config core.hooksPath .githooks`, which each clone has to run once.

The Dockerfile installs pnpm from the `@pnpm/exe.linux-*-musl` package for the build's architecture and refuses a tarball whose SHA-512 differs from the one in its `ARG` lines. Those sums match the lockfile, so a pnpm upgrade changes `packageManager` in `package.json`, the lockfile, and the version and both sums in the Dockerfile.

GitHub Actions runs `pnpm audit signatures`, `pnpm audit --audit-level=moderate`, `pnpm check`, `pnpm build`, and gitleaks on each push to `main` or `dev` and each pull request, from `.github/workflows/ci.yml`. It also runs them on `main` every day at 06:17 UTC, so a new advisory fails a run without a push. Dependabot alerts cannot do this, because GitHub's dependency graph reads only the first YAML document in `pnpm-lock.yaml`, which pins pnpm itself. GitHub turns that schedule off after 60 days with no activity in the repository. Dependabot opens weekly pull requests against `dev` for npm packages, Actions, and the Docker base image, and waits 7 days after a release, which matches `minimumReleaseAge` in `pnpm-workspace.yaml`. Dependabot skips major versions of TypeScript, because typescript-eslint 8.74.0 accepts only TypeScript below 6.1.0, and of the Node image, because the Node major is also set in `engines`, the esbuild target, and CI. Actions and images are pinned to a commit SHA or digest, with the version in a comment or tag.

Docker's socket is blocked by the Claude Code sandbox, so Docker commands need the sandbox turned off for that one command. That includes `git commit`, because the pre-commit hook runs gitleaks in Docker.

## Branches

Development happens on `dev`. `main` holds only released code and is protected on GitHub, so it changes only through a pull request from `dev` that passes CI.

To release:

1. On `dev`, move the items under `## [Unreleased]` in `CHANGELOG.md` to a new version heading with the date, and set that version in `package.json` and the plugin's `manifest.json`.
2. Open a pull request from `dev` to `main` and merge it once CI passes.
3. Tag the merge commit on `main` as `v<version>`.

## Testing against Sketch

The Claude Code sandbox blocks `sketchtool` and Apple Events, so a live check against Sketch needs the sandbox turned off for that one command, or Blake runs it from `docs/install.md`. Test against a copy of the design system file, never the original.

## Dev ports

Block 24220 to 24229 is reserved in `digitalblake-system-setup/notes/dev-ports.md`. The server uses stdio and needs no port.
