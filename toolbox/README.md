# MATLAB Toolbox

- Look things over generally
- Update userhooks
- Run tests, fix any bad namespace references or failed +internal methods
- Update gettingStarted.mlx
- Run projectfile when ready
- Delete _Contents.m and run tbx.internal.makecontents
- Delete _toolboxPackaging; `releasefile` packages the toolbox (see Build
  workflow below), so no packaging prj is made by hand

## Build workflow

One project uses four build files. All of them run headless.

- `mproject.toml` declares the project's dependencies (projects and
  toolboxes by the names in the manager's project and toolbox
  directories). It is the one declared source: `workon`
  resolves it at activation and the Project generator derives
  Referenced Projects from it. It never lists files.
- `projectfile.m` (project root) creates or updates the MATLAB Project
  through manager's `createMatlabProject`, which imports the toolbox
  folder, generates Referenced Projects from the manifest, and can sync
  missing required files into the Project.
- `buildfile.m` (project root) is the `buildtool` plan: `check` (zero
  code issues over `toolbox/` and `test/`), `test` (the suites in
  `test/`), `contents` (regenerate Contents.m), `docs`, and `release`. It must
  stay at the project root: `buildtool` discovers build files only in
  the current folder and its parents, so a nested copy scopes its tasks
  to the nested folder and reports success without checking the code.
  `buildtool docs` calls the project's local `internal.makedocs`. Set
  `M2HTML_PATH` or add m2html to the path for function documentation.
  Documentation is an explicit build operation, separate from release gates.
- `releasefile.m` (project root) packages `toolbox/` into a versioned
  `.mltbx` under `release/`. Options come from
  `<namespace>.internal.releaseoptions`: the Project's embedded Package
  Toolbox task when one exists, otherwise constructed from the
  `toolbox/` folder with the deterministic `<sanitized>-<hash>-toolbox`
  identifier (stable across releases, distinct across project names).
  The version is always pinned from `version.txt`. `buildtool release`
  runs check and test first, then calls the same `releasefile`.

Two more concepts complete the project surface:

- `setupfile.m` (project root) adds the toolbox to the path for a user
  without manager or an open Project. The name is "setup", not
  "install", because a source checkout has no install step beyond the
  path (an `.mltbx` install is MATLAB's own Add-On mechanism).
- `userhooks/` holds project-specific startup behavior; environment
  and data-path setup belongs there, never in the build files.

To cut a release: update `toolbox/version.txt` (shipped with the
package so installed code reports its own version), run
`buildtool release`, and pick up the `.mltbx` from `release/`. The
manifest test in `test/` verifies what a release would ship without
packaging one.

## Getting Started

__ is a MATLAB&reg; toolbox for ... Thanks for checking it out. If you're just getting started, here's what we recommend:

* First, open the live script `gettingStarted.mlx` for instructions on installing the toolbox.
* Next, work through the tutorials in order (`toolbox/examples/example01.mlx`, ``toolbox/examples/example02.mlx`, etc).

To get more help:

* 

To contribute:

* Open an issue

To run the test suite:

* Tests are located in `test/`

* The toolbox installation file is in `release/`

## Toolbox Features

This demonstrates a number of MATLAB features, including:

* [MATLAB Toolbox Best Practices](https://github.com/mathworks/toolboxdesign)
* [Argument Validation](https://www.mathworks.com/help/matlab/matlab_prog/function-argument-validation-1.html)
* [Custom Suggestions and Tab Completion](https://www.mathworks.com/help/matlab/matlab_prog/customize-code-suggestions-and-completions.html)
* [Toolbox Packaging](https://www.mathworks.com/help/matlab/matlab_prog/create-and-share-custom-matlab-toolboxes.html)
* [Namespaces](https://www.mathworks.com/help/matlab/matlab_oop/scoping-classes-with-packages.html), also known as packages
* [Function-Based Unit Tests](https://www.mathworks.com/help/matlab/function-based-unit-tests.html)
* [MATLAB Apps](https://www.mathworks.com/help/matlab/gui-development.html)
* [Live Tasks](https://www.mathworks.com/help/matlab/develop-live-editor-tasks.html)
* [MATLAB Projects](https://www.mathworks.com/help/matlab/projects.html)
* [`buildtool`](https://www.mathworks.com/help/matlab/matlab_prog/overview-of-matlab-build-tool.html)

## Contributing

## License

The license is available in the License.txt file in this GitHub repository.

## Local tooling snapshots

Development checkouts and distributed toolboxes run their own tooling copies.
They do not load internal helpers from a maintained MatFuncLib checkout at runtime.
`tooling-sources.json` names each maintained source, copied file, owner and refresh rule.
Named differences retain their reasons; a refresh must not flatten them.
`tooling-provenance.json` records the selected namespace, source paths and file hashes.
Startup does not refresh either file or any tooling copy.

Successful `mkproject(name, maketoolbox=true)` seeds and stamps the destination.
For an existing nonempty project, it returns a separate stage as its second output.
That stage receives namespace changes and provenance, without registration or MATLAB Project creation.
Merge the staged files deliberately; the original project and its sandbox remain intact.

The `toolingsnapshot` command lives in MatFuncLib's `functools` folder.
Put that command on the MATLAB path before running these examples.
For a fresh, unstamped copy whose namespace is already converted, run:

```matlab
source = "/path/to/matfunclib";
project = "/path/to/project";
toolingsnapshot("stamp", project, SourceRoot=source, Namespace="example");
```

Stamp checks the copied files and writes provenance. It does not copy or repair files.
Use `check` for an existing stamp:

```matlab
toolingsnapshot("check", project);
toolingsnapshot("check", project, SourceRoot=source);
```

The first check compares local managed files with recorded hashes, without reading a source checkout.
The second also compares the current maintained sources and template.
Neither check establishes functional correctness or resolves declared dependencies.

Refresh is an explicit development operation:

```matlab
toolingsnapshot("refresh", project, SourceRoot=source);
```

Refresh requires unchanged managed local files and compatible catalogue membership.
Local edits, unclassified private helpers and changed source/copy pins stop it before writes.
Reconcile those differences first; do not discard local work to make a check pass.
The command does not refresh project-owned files, including build scripts, README and completion metadata.
Merge changes to those files manually. Public additions and the project's public Contents file also remain local.
Managed internal helpers and their Contents file follow the catalogue's refresh rules.

Function documentation still requires m2html. The direct entry point accepts an explicit folder:

```matlab
tbx.internal.makedocs(Parts="functions", M2htmlPath="/path/to/m2html");
```

Replace `tbx` with the project's namespace.
An empty `M2htmlPath` uses `M2HTML_PATH`, then m2html on the MATLAB path.
The separate `buildtool docs` task uses those environment/path inputs and remains outside release prerequisites.
