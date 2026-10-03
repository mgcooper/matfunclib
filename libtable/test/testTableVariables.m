classdef testTableVariables < matlab.unittest.TestCase
   %TESTTABLEVARIABLES Protect variable ordering and native stack behavior.
   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve the public functions and their tracked dependencies.
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
            root, 'IncludingSubfolders', true));
      end
   end
   methods (Test)
      function reorderRetainsUnspecifiedVariablesOnce(testCase)
         % Reordering changes columns while preserving metadata and values.
         T = table([1; 2], [3; 4], [5; 6], ...
            'VariableNames', {'a', 'b', 'c'}, 'RowNames', {'r1', 'r2'});
         T.Properties.VariableUnits = {'m', 's', 'K'};
         expected = T(:, {'c', 'a', 'b'});
         returned = reordervars(T, ["c", "a"]);
         testCase.verifyEqual(returned, expected)
         expected = T(:, {'c', 'a'});
         returned = reordervars(T, ["c", "a"], keepMissingVars=false);
         testCase.verifyEqual(returned, expected)
      end
      function reorderHandlesTimetableAndEmptySelections(testCase)
         % Empty selections retain or remove all columns according to the option.
         T = timetable(days([0; 1]), [1; 2], [3; 4], ...
            'VariableNames', {'a', 'b'});
         expected = T(:, {'b', 'a'});
         returned = reordervars(T, ["b", "a"]);
         testCase.verifyEqual(returned, expected)
         returned = reordervars(T, strings(1, 0));
         testCase.verifyEqual(returned, T)
         expected = T(:, []);
         returned = reordervars(T, strings(1, 0), keepMissingVars=false);
         testCase.verifyEqual(returned, expected)
      end
      function reorderRejectsUnknownVariables(testCase)
         % Native table indexing provides a meaningful missing-variable error.
         T = table(1, 'VariableNames', {'a'});
         testCase.verifyError(@() reordervars(T, "missing"), ...
            'MATLAB:table:UnrecognizedVarName')
      end
      function stackDefaultsMatchNativeOperation(testCase)
         % The wrapper must preserve the public stack defaults.
         T = table([1; 2], [3; 4], 'VariableNames', {'z', 'a'});
         expected = stack(T, {'z', 'a'});
         returned = stackvars(T);
         testCase.verifyEqual(returned, expected)
      end
      function stackPreservesSelectedOrderAndOptions(testCase)
         % A constant column accompanies an explicitly ordered subset.
         T = table([1; 2], [3; 4], [5; 6], ...
            'VariableNames', {'z', 'a', 'id'});
         expected = stack(T, {'z', 'a'}, 'ConstantVariables', 'id', ...
            'NewDataVariableName', 'value', 'IndexVariableName', 'source');
         expected = sortrows(expected, 'source');
         returned = stackvars(T, {'z', 'id', 'a'}, ...
            ConstantVariables="id", NewDataVariableNames="value", ...
            IndexVariableName="source");
         testCase.verifyEqual(returned, expected)
         expected = sortrows(expected, 'id');
         returned = stackvars(T, {'z', 'a'}, ...
            ConstantVariables="id", NewDataVariableNames="value", ...
            IndexVariableName="source", SortBy="id");
         testCase.verifyEqual(returned, expected)
      end
      function stackSupportsTimetableAndEmptyRows(testCase)
         % Native stack defines row times and empty output variable types.
         T = timetable(days([0; 1]), [1; 2], [3; 4], ...
            'VariableNames', {'z', 'a'});
         expected = stack(T, {'z', 'a'});
         returned = stackvars(T);
         testCase.verifyEqual(returned, expected)
         T = T([], :);
         expected = stack(T, {'z', 'a'});
         returned = stackvars(T);
         testCase.verifyEqual(returned, expected)
         testCase.verifyError(@() stackvars(table(1), "missing"), ...
            'MATLAB:table:UnrecognizedVarName')
      end
   end
end
