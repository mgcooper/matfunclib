# Focused table and struct checks

Run the library suites from the repository root with MATLAB R2025b:

```matlab
assertSuccess(runtests({'libtable/test', 'libstruct/test'}))
```

The class-based suites add this checkout to the path with a `PathFixture`.
The expected summary is `0 Failed, 0 Incomplete`.
`testTableComposition` checks mapping, table concatenation, row labels, and properties.
`testTableVariables` checks ordering and compares stacking with native MATLAB behavior.
`testTimetablereduce` checks calculated statistics, metadata, and invalid dimensions.
`testStructOperations` checks field values, array shapes, and nested field names.

The scalar index regression used by `stderr` also has a focused command:

```matlab
assertSuccess(runtests('libarrays/test/testSetnanIndices.m'))
```

`totimetable` remains unfinished. Its former template test supplied undefined
data and generic numeric assertions. It protected no timetable behavior.
The repeating inputs and output model require a separate owner decision.
