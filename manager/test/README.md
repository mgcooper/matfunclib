# Manager activation checks

Run the manager suite from the repository root with tracked dependencies.
Each run must use one owned temporary root outside the checkout.

```sh
scratch=$(mktemp -d /tmp/manager-tests-XXXXXX)
trap 'rm -rf "$scratch"' EXIT INT TERM
mkdir "$scratch/prefs"
: > "$scratch/startup.m"
C6Y_TESTROOT="$PWD" MATLAB_PREFDIR="$scratch/prefs" TMPDIR="$scratch/" \
  /Applications/MATLAB_R2025b.app/bin/matlab -nodisplay -nosplash \
  -sd "$scratch" -batch \
  "assertSuccess(runtests(fullfile(getenv('C6Y_TESTROOT'),'manager','test')))"
```

Success requires zero failed or incomplete tests. Inspect the actual results.
`testActivation` drives real registries and same-name package calls with
independent literal results. It covers default checkout precedence, explicit
ordering, exclusions, ordinary toolbox activation, goto and failure state.
The fixtures restore the caller's path, folder and redirected environment.

`testActivationLifecycle` covers separate direct, working and dependency owners,
shared and nested dependencies, environment conflicts, failed entry, user path
edits, cached Setup selection and repair. Its bootstrap regression checks
checkout precedence after sibling-library paths are restored.
Run only the activation suites by replacing the batch expression with:

```matlab
assertSuccess(runtests({fullfile(getenv('C6Y_TESTROOT'),'manager','test','testActivation'), ...
   fullfile(getenv('C6Y_TESTROOT'),'manager','test','testActivationLifecycle')}))
```

Read the [activation guide](../ACTIVATION.md) for ownership and recovery rules.
Use isolated preferences and scratch copies for native Project integration.
Do not open a live implementation Project as a test fixture.

Project activation adds paths without opening a MATLAB Project or disabling an
add-on. An explicit `pathloc='-end'` retains append behavior. Exclusions affect
paths being added; they do not remove paths already present in the session.
`which -all` alone does not establish every folder's presence on the path.
The empty startup file prevents the test process from running HOME startup hooks.
The core GNU Octave activation smoke test passes through built-in path operations.
That result does not qualify full boot, registry writes or working transitions.
Keep the broader Octave parser, exclusion and registry-write work separate.
