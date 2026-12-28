# Contributing

## Branch & Commit Conventions

Use feature branches (`feat/...`, `fix/...`, `docs/...`, `ci/...`) and conventional commit prefixes:
- `feat:` New functionality
- `fix:` Bug fix
- `refactor:` Code restructuring without behavior change
- `test:` Tests
- `docs:` Documentation
- `ci:` GitHub Actions workflows
- `security:` Security hardening

## Before Pushing

1. Verify no secrets, certificates, or pairing files are staged.
2. Confirm `project.yml` and `Resources/Info.plist` remain valid.
3. Update `IMPLEMENTATION_STATUS.md` if module status changed.
4. Keep changes truthful — never fake unimplemented features as complete.
