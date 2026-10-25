# Project availability and working state

`activate` makes code available while keeping the current working project.
Use `workon` to select the project you are working in.

| Command | Effect |
| --- | --- |
| `activate('B', 'asproject', true)` | Acquire direct availability for registered project B and its declared dependencies. |
| `deactivate('B', 'asproject', true)` | Release B's direct reason. Other owners retain their contributions. |
| `workon('A', 'updatefiles', false)` | Select A, acquire its dependencies, enter its folder and run working configuration. |
| `workoff('updatefiles', false)` | Release the working reason and select `default`; retain direct activations. |

Names use the toolbox registry unless `asproject=true` is present.
Completion lists combine project and toolbox names, but do not select a registry.
Use the explicit option even when only one registry currently contains the name.

## Navigation and path requests

`activate` keeps the current folder unless you request navigation:

```matlab
activate('B', 'goto', 'asproject', true)
activate('B', 'asproject', true, 'goto')
activate('B', 'asproject', true, 'goto', true)
```

`goto=false` suppresses navigation. Conflicting duplicate options fail before entry.
Successful navigation saves the previous folder in `OLD_CWD`.
`cdproject` and `cdtoolbox` use the same successful-navigation convention.
Activation without navigation does not change the folder or editor files.

Project paths normally precede existing paths. `pathloc='-end'` appends them.
An explicit `except` or `pathloc` updates that owner's request.
Repeating a call without those options retains its previous request.
Exclusions affect the owner's contribution; they cannot remove another owner's paths.

## Shared ownership and configuration

Direct activation, working selection and each dependency relation have separate reasons.
If B and C depend on D, releasing B preserves D for C.
Activating D directly preserves it after both parents release it.
Repeated activation needs only one corresponding release.

The session ledger remembers safe Setup path selection and repairs missing paths.
It does not rerun Setup, Config or userhooks for an idempotent repair.
Activation runs only path-selection Setup/setup, with working hooks disabled.
Working entry retains Config and userhooks. Scripts must keep external side effects
out of path-selection Setup; rollback covers manager-owned effects only.

Projects can declare literal environment values in `mproject.toml`:

```toml
[activation.environment]
EXAMPLE_INPUT_ROOT = "/data/example"
```

Equal values can share an owner. Conflicting values fail before changing state.
Release restores a prior value only if the manager's applied value still matches.
The manager warns and preserves a value the user changed after acquisition.
It also preserves intervening path edits and paths that existed before acquisition.

Only working entry and exit select `MATLAB_ACTIVE_PROJECT`,
`MATLAB_ACTIVE_PROJECT_PATH` and `MATLAB_ACTIVE_PROJECT_DATA_PATH`.
Temporary project activation preserves that working context.

## Native Projects and checkout selection

Open a native MATLAB Project explicitly after starting the manager.
Native ownership and manager reasons coexist. Closing a Project can remove paths.
Repair a direct activation by repeating its `activate` call.
Repair the current working project with `workon(name, 'updatefiles', false)`.
These calls do not require hooks, editor operations or a new direct activation.
Manager startup paths remain session infrastructure after native close.
The generated native references remain intact.

Path selection controls later ordinary function lookup.
It does not rewrite an existing function handle or change how MATLAB resolves
code in the current folder. Move out of a conflicting checkout before lookup.
Do not clear the workspace or unrelated handles to switch a checkout.

GroupStats help resolves from the selected checkout.
A missing checkout help page raises an error instead of using an installed copy.
Request a returned help path to inspect it without opening a browser.
IMCRT Setup selects `src/mcrt.m`; historical example kernels stay outside its paths.

ICoM uses `pfa.projectconfig` for raw, derived-input and optional output roots.
Supplied `RawInputRoot`, `DerivedInputRoot` and `OutputRoot` values take precedence.
The pure reader creates no output folder and does not select a working project.
Pass `Config=config` to the supported input readers, or pass the config struct
as the final argument to `pfa.internal.matfilepath`.
Explicit working configuration can adopt legacy `USER_DATA_PATH` for that checkout.
Temporary activation does not change it.
Combined RCP Stats loading remains unsupported and raises a named error.

## Checks and limits

Run the [manager regression checks](test/README.md) before changing this behavior.
The tests cover independent owners, path edits, declared values, failed entry and repair.
Native Project and consumer qualification also require isolated integration probes.
The bounded GNU Octave smoke check covers core activation, shared dependencies,
declared values and navigation. It does not qualify full boot, registry writes,
working transitions or native MATLAB Projects under Octave.
