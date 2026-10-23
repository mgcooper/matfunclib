# Function tooling checks

These commands inspect source and copied tooling. They do not replace functional tests.
Run them with `functools` on the MATLAB path.

## Tracked caller accounting

Run the checker from an isolated tracked checkout with its library folders on the path:

```matlab
report = checkTrackedCallers(repositoryRoot);
save("tracked-callers.mat", "report");
assert(report.GuardPassed);
```

Git's index selects the MATLAB input files. The checker reads their current checkout bytes.
Ignored files and untracked candidates are outside that roster.
Use the intended tracked candidate when qualifying a change.

`report.Inputs` retains hashes, separate parser, analyzer and binding states, dependencies and call sites.
`GuardPassed` requires complete input accounting and successful analysis.
Parser, analyzer and binding failures block the guard even when a Bead owns their debt.
Missing or untracked named targets and computed dispatch require current source-bound dispositions.
Owned debt remains visible in a passing report.
Passing does not prove that every runtime target resolves or that the functions execute correctly.
Variable indexing, input-handle calls and object dispatch remain visible as runtime-dependent limits.
Supported literal dispatch providers are checked as named targets; generated names require dispositions.
The experimental `mtree` interface depends on the MATLAB release; retain the release with the report.
The checker leaves Java lookup descriptions unresolved when it cannot establish provider provenance.
The report retains those descriptions to distinguish analysis limits from confirmed missing providers.

The default dispositions file is `functools/trackedCallerDispositions.json` under the analyzed checkout.
To select another file, use:

```matlab
report = checkTrackedCallers(repositoryRoot, DispositionsFile=dispositionsFile);
```

Each disposition binds a source hash and call site. Stale entries fail validation.
An absent default file means no dispositions; an absent explicit file is an error.
Inspect the report and diagnostics before accepting or changing a disposition.

## Copied tooling

`toolingsnapshot` records, checks or refreshes local toolbox tooling:

```matlab
toolingsnapshot("stamp", projectRoot, SourceRoot=matfunclibRoot, Namespace="example");
toolingsnapshot("check", projectRoot);
toolingsnapshot("check", projectRoot, SourceRoot=matfunclibRoot);
toolingsnapshot("refresh", projectRoot, SourceRoot=matfunclibRoot);
```

Use `stamp` only for a fresh copy after its namespace conversion.
It validates files and writes provenance; it does not create or repair the copied files.
Local `check` compares recorded hashes without a maintained source checkout.
Adding `SourceRoot` also checks maintained sources and template bytes.
Every mismatch throws; a successful report confirms those checks, not functional or dependency qualification.

Refresh requires unchanged managed local files and compatible catalogue membership.
It retains named differences and does not overwrite project-owned files or public additions.
Changed pins and private-helper membership require deliberate reconciliation.
Startup never calls this command. Toolbox runtime continues to use its local helper copies.
See [the template README](../toolbox/README.md#local-tooling-snapshots) for ownership and manual merge rules.
