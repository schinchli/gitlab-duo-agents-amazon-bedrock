
## This Copy: a Demo Shop

This private copy is used to try security scanning and coding agents. In this copy only:

- Treat security findings as real. Fixing one is wanted, even if a hacking challenge stops being solvable.
- `npm run test:server` must pass. Tests under `test/api` that prove a vulnerability works may fail after that vulnerability is fixed; update those tests in the same merge request.
- Run one API test file with `node --import ./test/api/helpers/test-env.mjs --import tsx --test --test-force-exit test/api/search.test.ts`.
- Check types with `npx tsc --noEmit` and style with `npx eslint <changed files>`.
- Keep merge requests small: the change, its tests, nothing else.
