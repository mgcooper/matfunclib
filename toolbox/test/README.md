# Shared documentation source checks

Run these tests from the Matfunclib repository root with headless MATLAB.
Set `M2HTML_PATH` to an installed m2html folder that holds `m2html.m` and
its native `templates/blue` folder. Put Graphviz `dot` on the system path
for m2html's dependency graphs. The tests copy m2html before changing a
project template; the installed copy remains unchanged.

Use one temporary root outside the repository for preferences and fixtures:

```sh
task_root=$(mktemp -d /tmp/tbx-docs-tests-XXXXXX)
trap 'rm -rf -- "$task_root"' EXIT INT TERM
mkdir "$task_root/prefs"
export MATLAB_PREFDIR="$task_root/prefs"
export TMPDIR="$task_root/"
export M2HTML_PATH=/path/to/m2html
matlab -nodisplay -nosplash -batch "assertSuccess(runtests({'toolbox/test/testMakeContents.m','toolbox/test/testBuildfile.m','toolbox/test/testReleaseOptions.m','toolbox/test/testMakedocs.m','toolbox/test/testRepeatedImages.m'}))"
```

Use the installed MATLAB executable when `matlab` is absent from the path.
Success requires zero failed and zero incomplete tests. Inspect the generated
pages and native results as well as the exit status.

`testMakedocs` builds generic documentation pages, a landing page, public
function pages and a real search database. It checks legacy and named part
selectors, dependency resolution, project templates and caller-state recovery.
It also exercises the template's live-script export and conversion.
Its temporary help product supplies both `info.xml` and `helptoc.xml`.

`testRepeatedImages` checks deterministic PNG comparisons and HTML changes.
The first equal image and each distinct image must remain. The checks cover
indexed colors, transparency, UTF-8, attribute variants, shared references,
read failures and references outside the page folder. An intentional identical
repeat appears only once, as the makedocs help states.

The launcher can retain generated documentation before cleanup when
`MATFUNCLIB_DOCS_ARTIFACTS` names an owned output folder.
This captures actual native outputs; it does not change publication behavior.
Timing observations from functional tests do not qualify quiet-host performance.
