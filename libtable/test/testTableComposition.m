classdef testTableComposition < matlab.unittest.TestCase
   %TESTTABLECOMPOSITION Protect container mapping and table concatenation.
   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve helpers from this isolated checkout.
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
            root, 'IncludingSubfolders', true));
      end
   end
   methods (Test)
      function mappingPreservesContainers(testCase)
         % The identity operation must preserve values, metadata and shape.
         T = table([1; 2], 'VariableNames', {'x'});
         T.Properties.VariableUnits = {'m'};
         TT = timetable(days([0; 1]), [3; 4], 'VariableNames', {'y'});
         inputs = {T, {T, TT; TT, T}, ...
            reshape(struct('first', {T, TT, TT, T}, ...
            'second', {TT, T, T, TT}), 2, 2), cell(0, 2), ...
            struct(), struct('first', cell(0, 2))};
         for k = 1:numel(inputs)
            expected = inputs{k};
            returned = tablemap(@(tbl) tbl, expected);
            testCase.verifyEqual(returned, expected)
         end
      end
      function mappingRunsConsumerComposition(testCase)
         % A per-table calculation supports the merra caller's container use.
         TT = timetable(days([0; 1; 2; 3]), [1; 3; 5; 7]);
         inputs = struct('rain', TT, 'snow', TT);
         expected = struct('rain', retime(TT, 'regular', @mean, ...
            'TimeStep', days(2)), 'snow', retime(TT, 'regular', @mean, ...
            'TimeStep', days(2)));
         returned = tablemap(@(tbl) retime(tbl, 'regular', @mean, ...
            'TimeStep', days(2)), inputs);
         testCase.verifyEqual(returned, expected)
      end
      function mappingRejectsInvalidMembers(testCase)
         % Reject invalid members before invoking a table operation.
         testCase.verifyError(@() tablemap(@(tbl) tbl, {table(), 1}), ...
            'tablemap:InvalidInput')
         testCase.verifyError(@() tablemap(@(tbl) tbl, struct('x', 1)), ...
            'tablemap:InvalidInput')
         testCase.verifyError(@() tablemap(@(tbl) tbl, 1), ...
            'tablemap:InvalidInput')
      end
      function stackingFillsMissingAndKeepsRowOrder(testCase)
         % Unique values expose dropped or reordered rows in the outer join.
         left = table([2; 1], [20; 10], 'VariableNames', {'x', 'a'});
         right = table(3, 30, 'VariableNames', {'x', 'b'});
         returned = stacktables(left, right);
         testCase.verifyEqual(returned.x, [2; 1; 3])
         testCase.verifyEqual(returned.a, [20; 10; NaN])
         testCase.verifyEqual(returned.b, [NaN; NaN; 30])
      end
      function stackingConvertsAllCharVariables(testCase)
         % Different char widths must concatenate for every char variable.
         left = table(['a'; 'b'], ['bc'; 'de'], [1; 2], ...
            'VariableNames', {'x', 'y', 'v'});
         right = table(['long'; 'wide'], ['f'; 'g'], [3; 4], ...
            'VariableNames', {'x', 'y', 'v'});
         returned = stacktables(left, right);
         testCase.verifyEqual(returned.x, ["a"; "b"; "long"; "wide"])
         testCase.verifyEqual(returned.y, ["bc"; "de"; "f"; "g"])
         testCase.verifyEqual(returned.v, [1; 2; 3; 4])
      end
      function stackingTimetablesPreservesTimes(testCase)
         % Timetables have row times rather than RowNames.
         left = timetable(days([2; 1]), [20; 10]);
         right = timetable(days(3), 30);
         left.Properties.VariableNames = {'x'};
         right.Properties.VariableNames = {'x'};
         left.Properties.DimensionNames{1} = 'Date';
         right.Properties.DimensionNames{1} = 'Date';
         left.Properties.VariableUnits = {'m'};
         right.Properties.VariableUnits = {'m'};
         left.Properties.VariableContinuity = "continuous";
         right.Properties.VariableContinuity = "continuous";
         returned = stacktables(left, right);
         testCase.verifyEqual(returned.Properties.RowTimes, days([2; 1; 3]))
         testCase.verifyEqual(returned.x, [20; 10; 30])
         testCase.verifyEqual(returned.Properties.DimensionNames, {'Date', 'Variables'})
         testCase.verifyEqual(returned.Properties.VariableUnits, {'m'})
         testCase.verifyEqual(returned.Properties.VariableContinuity, ...
            matlab.tabular.Continuity.continuous)
      end
      function stackingPreservesRowNames(testCase)
         % Duplicate names become data; unique names remain row names.
         left = table(1, 'VariableNames', {'x'}, 'RowNames', {'one'});
         right = table(2, 'VariableNames', {'x'}, 'RowNames', {'two'});
         returned = stacktables(left, right);
         testCase.verifyEqual(returned.Properties.RowNames, {'one'; 'two'})
         right.Properties.RowNames = {'one'};
         returned = stacktables(left, right);
         testCase.verifyEqual(returned.rowNames, ["one"; "one"])
         returned = stacktables(left, right, KeepRowNames=false);
         testCase.verifyEmpty(returned.Properties.RowNames)
      end
      function stackingPreservesEmptySchemaAndKeyNames(testCase)
         % The internal key must not overwrite an existing user variable.
         key = 'tpbedd3216830044debb7fc4c22fe01b92';
         left = table(8, 'VariableNames', {key});
         right = table(9, 'VariableNames', {key});
         returned = stacktables(left, right);
         testCase.verifyEqual(returned.(key), [8; 9])
         empty = table(zeros(0, 1), strings(0, 1), ...
            'VariableNames', {'x', 'label'});
         returned = stacktables(empty, empty);
         testCase.verifyEqual(returned, empty)
      end
      function stackingMergesCustomProperties(testCase)
         % Shared table properties must merge for both supported table types.
         inputs = {table(1, 'VariableNames', {'x'}), ...
            timetable(days(0), 1, 'VariableNames', {'x'})};
         for k = 1:numel(inputs)
            left = addprop(inputs{k}, 'Source', 'table');
            right = left;
            left.Properties.CustomProperties.Source = "left";
            right.Properties.CustomProperties.Source = "right";
            right.x = 2;
            returned = stacktables(left, right);
            testCase.verifyEqual(returned.Properties.CustomProperties.Source, ...
               ["left"; "right"])
            testCase.verifyEqual(returned.x, [1; 2])
         end
      end
      function duplicateRowNamesKeepUserColumn(testCase)
         % The row-label fallback must not overwrite an existing variable.
         left = table(1, 'VariableNames', {'rowNames'}, 'RowNames', {'one'});
         right = table(2, 'VariableNames', {'rowNames'}, 'RowNames', {'one'});
         returned = stacktables(left, right);
         testCase.verifyEqual(returned.rowNames, [1; 2])
         testCase.verifyEqual(returned.rowNames_1, ["one"; "one"])
      end
      function stackingRejectsMixedTypesAndPartialRowNames(testCase)
         % Preserve explicit errors for unsupported row-label combinations.
         left = table(1, 'VariableNames', {'x'}, 'RowNames', {'one'});
         right = table(2, 'VariableNames', {'x'});
         testCase.verifyError(@() stacktables(left, right), ...
            'MATLAB:table:IncorrectNumberOfRowNames')
         testCase.verifyError(@() stacktables(left, ...
            timetable(days(0), 1)), 'stacktables:MixedTypes')
         testCase.verifyError(@() stacktables(), 'stacktables:EmptyInput')
      end
      function explicitVerticalPreservesDefault(testCase)
         % The dimension option must retain the accepted vertical path.
         left = table([2; 1], [20; 10], 'VariableNames', {'x', 'a'});
         right = table(3, 30, 'VariableNames', {'x', 'b'});
         expected = table([2; 1; 3], [20; 10; NaN], [NaN; NaN; 30], ...
            'VariableNames', {'x', 'a', 'b'});
         returned = stacktables(left, right, Dimension=1);
         testCase.verifyEqual(returned, expected)
      end
      function horizontalPreservesDataAndVariableOrder(testCase)
         % Horizontal composition must retain char data without conversion.
         left = table([1; 2], ['a'; 'b'], 'VariableNames', {'z', 'label'});
         right = table([3; 4], 'VariableNames', {'a'});
         returned = stacktables(left, right, Dimension=2);
         expected = table([1; 2], ['a'; 'b'], [3; 4], ...
            'VariableNames', {'z', 'label', 'a'});
         testCase.verifyEqual(returned, expected)
      end
      function horizontalRequiresCompatibleRows(testCase)
         % Labels must agree even when the caller omits them from the output.
         left = table([1; 2], 'VariableNames', {'a'}, ...
            'RowNames', {'one', 'two'});
         right = table([3; 4], 'VariableNames', {'b'}, ...
            'RowNames', {'one', 'two'});
         returned = stacktables(left, right, Dimension=2);
         testCase.verifyEqual(returned.Properties.RowNames, {'one'; 'two'})
         returned = stacktables(left, right, Dimension=2, KeepRowNames=false);
         testCase.verifyEmpty(returned.Properties.RowNames)
         right.Properties.RowNames = {'two', 'one'};
         testCase.verifyError(@() stacktables(left, right, Dimension=2, ...
            KeepRowNames=false), 'stacktables:RowIdentityMismatch')
         right.Properties.RowNames = {};
         testCase.verifyError(@() stacktables(left, right, Dimension=2), ...
            'stacktables:RowIdentityMismatch')
      end
      function horizontalTimetablesRequireOrderedTimes(testCase)
         % Matching times retain order; reordered times must not trigger a join.
         left = timetable(days([2; 1]), [1; 2], 'VariableNames', {'a'});
         right = timetable(days([2; 1]), [3; 4], 'VariableNames', {'b'});
         returned = stacktables(left, right, Dimension=2);
         expected = timetable(days([2; 1]), [1; 2], [3; 4], ...
            'VariableNames', {'a', 'b'});
         testCase.verifyEqual(returned, expected)
         right.Properties.RowTimes = days([1; 2]);
         testCase.verifyError(@() stacktables(left, right, Dimension=2), ...
            'stacktables:RowIdentityMismatch')
      end
      function horizontalPreservesEmptyRowContext(testCase)
         % Empty variables and empty rows must not erase the other input's data.
         emptyColumns = table('Size', [2 0]);
         data = table([1; 2], 'VariableNames', {'a'});
         returned = stacktables(emptyColumns, data, Dimension=2);
         testCase.verifyEqual(returned, data)
         returned = stacktables(data, emptyColumns, Dimension=2);
         testCase.verifyEqual(returned, data)
         returned = stacktables(emptyColumns, emptyColumns, Dimension=2);
         testCase.verifySize(returned, [2 0])
         left = table(zeros(0, 1), 'VariableNames', {'a'});
         right = table(strings(0, 1), 'VariableNames', {'b'});
         returned = stacktables(left, right, Dimension=2);
         testCase.verifySize(returned, [0 2])
         testCase.verifyEqual(returned.Properties.VariableNames, {'a', 'b'})
         emptyTime = table2timetable(emptyColumns, 'RowTimes', days([2; 1]));
         timeData = timetable(days([2; 1]), [1; 2], 'VariableNames', {'a'});
         returned = stacktables(emptyTime, timeData, Dimension=2);
         testCase.verifyEqual(returned, timeData)
         returned = stacktables(timeData([], :), emptyTime([], :), Dimension=2);
         testCase.verifySize(returned, [0 1])
         testCase.verifyEqual(returned.Properties.RowTimes, days(zeros(0, 1)))
      end
      function horizontalRejectsInvalidComposition(testCase)
         % Rejection prevents automatic renaming or row alignment.
         left = table([1; 2], 'VariableNames', {'a'});
         testCase.verifyError(@() stacktables(left, left, Dimension=2), ...
            'stacktables:DuplicateVariables')
         right = table(3, 'VariableNames', {'b'});
         testCase.verifyError(@() stacktables(left, right, Dimension=2), ...
            'stacktables:HeightMismatch')
         testCase.verifyError(@() stacktables(left, Dimension=0), ...
            'stacktables:InvalidDimension')
         testCase.verifyError(@() stacktables(left, Dimension=NaN), ...
            'stacktables:InvalidDimension')
         testCase.verifyError(@() stacktables(left, timetable(days(0), 1), ...
            Dimension=2), 'stacktables:MixedTypes')
      end
      function synchronizationRetainsVerticalConsumerBehavior(testCase)
         % The synchronization caller still stacks repeated times by input.
         times = datetime(2020, 1, 1) + days([0; 1; 2]);
         left = timetable(times([1 3]), [10; 30], 'VariableNames', {'x'});
         right = timetable(times([2 3]), [20; 40], 'VariableNames', {'x'});
         returned = synchronizeTimeTables(left, right, ...
            newTimes=times, stacktables=true);
         testCase.verifyEqual(returned.Properties.RowTimes, [times; times])
         testCase.verifyEqual(returned.x, [10; NaN; 30; NaN; 20; 40])
      end
   end
end
