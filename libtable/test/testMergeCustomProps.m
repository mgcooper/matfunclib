classdef testMergeCustomProps < matlab.unittest.TestCase
   %TESTMERGECUSTOMPROPS Protect property retention, scope and value alignment.
   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve dependencies from the isolated candidate checkout.
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
            root, 'IncludingSubfolders', true));
      end
   end
   methods (Test)
      function retainsUnionAndFirstInputNames(testCase)
         % Names shared by only two inputs must survive the default union.
         first = addprop(table(1), {'First', 'Pair', 'All'}, ...
            {'table', 'table', 'table'});
         first.Properties.CustomProperties.First = "first";
         first.Properties.CustomProperties.Pair = "one";
         first.Properties.CustomProperties.All = "one";
         second = addprop(table(2), {'Pair', 'All', 'Later'}, ...
            {'table', 'table', 'table'});
         second.Properties.CustomProperties.Pair = "two";
         second.Properties.CustomProperties.All = "two";
         second.Properties.CustomProperties.Later = "later";
         third = addprop(table(3), 'All', 'table');
         third.Properties.CustomProperties.All = "three";
         returned = mergeCustomProps(first, second, third);
         testCase.verifyEqual(sort(fieldnames(returned)), ...
            {'All'; 'First'; 'Later'; 'Pair'})
         testCase.verifyEqual(returned.Pair, ["one"; "two"])
         testCase.verifyEqual(returned.All, ["one"; "two"; "three"])
         testCase.verifyEqual(returned.First, "first")
         testCase.verifyEqual(returned.Later, "later")
         returned = mergeCustomProps(first, second, third, ...
            KeepUniqueProps=false);
         testCase.verifyEqual(sort(fieldnames(returned)), ...
            {'All'; 'First'; 'Pair'})
         testCase.verifyEqual(returned.Pair, ["one"; "two"])
         returned = mergeCustomProps(first);
         testCase.verifyEqual(returned.First, "first")
      end
      function stackOptionsReachMetadataMerge(testCase)
         % The public composition options must control later-only names.
         left = table(1, 'VariableNames', {'a'});
         right = testMergeCustomProps.withProperty( ...
            table(2, 'VariableNames', {'b'}), 'Later', 'table', "right");
         for dimension = [1 2]
            returned = stacktables(left, right, Dimension=dimension);
            testCase.verifyEqual(returned.Properties.CustomProperties.Later, ...
               "right")
            returned = stacktables(left, right, Dimension=dimension, ...
               KeepUniqueProps=false);
            testCase.verifyEmpty( ...
               fieldnames(returned.Properties.CustomProperties))
         end
      end
      function variableMetadataFollowsVerticalOutput(testCase)
         % Output order comes from the data join, not the first input's order.
         left = testMergeCustomProps.withProperty( ...
            table(1, 2, 'VariableNames', {'z', 'a'}), ...
            'Units', 'variable', [30 10]);
         right = testMergeCustomProps.withProperty( ...
            table(3, 4, 'VariableNames', {'b', 'a'}), ...
            'Units', 'variable', [20 10]);
         returned = stacktables(left, right);
         reordered = returned(:, {'b', 'z', 'a'});
         testCase.verifyEqual(reordered.Properties.CustomProperties.Units, ...
            [20 30 10])
         subset = reordered(:, 'z');
         testCase.verifyEqual(subset.Properties.CustomProperties.Units, 30)
         returned = mergeCustomProps(left, right);
         testCase.verifyEqual(returned.Units, [30 10 20])
         returned = mergeCustomProps(left, right, ...
            VariableNames=["b", "a", "z"]);
         testCase.verifyEqual(returned.Units, [20 10 30])
      end
      function variableMetadataFollowsHorizontalOutput(testCase)
         % Subsetting must keep horizontal metadata with its source variables.
         left = testMergeCustomProps.withProperty( ...
            table(1, 2, 'VariableNames', {'z', 'a'}), ...
            'Units', 'variable', [30 10]);
         right = testMergeCustomProps.withProperty( ...
            table(3, 'VariableNames', {'b'}), 'Units', 'variable', 20);
         returned = stacktables(left, right, Dimension=2);
         testCase.verifyEqual(returned.Properties.CustomProperties.Units, ...
            [30 10 20])
         subset = returned(:, {'b', 'z'});
         testCase.verifyEqual(subset.Properties.CustomProperties.Units, [20 30])
         returned = mergeCustomProps(left, right, Dimension=2, ...
            VariableNames=["b", "a", "z"]);
         testCase.verifyEqual(returned.Units, [20 10 30])
      end
      function tableMetadataKeepsWidthSizedValues(testCase)
         % Width-sized table values must not become variable metadata.
         source = testMergeCustomProps.withProperty( ...
            table(1, 2, 'VariableNames', {'a', 'b'}), ...
            'Bounds', 'table', [10 20]);
         returned = stacktables(source);
         subset = returned(:, 'b');
         testCase.verifyEqual(subset.Properties.CustomProperties.Bounds, ...
            [10 20])
         subset = returned(:, []);
         testCase.verifyEqual(subset.Properties.CustomProperties.Bounds, ...
            [10 20])
      end
      function scopeConflictsFailInBothRetentionModes(testCase)
         % A shared name cannot change its declaration during composition.
         left = testMergeCustomProps.withProperty(table(1), ...
            'Label', 'table', 10);
         right = testMergeCustomProps.withProperty(table(2), ...
            'Label', 'variable', 10);
         for keep = [false true]
            testCase.verifyError(@() mergeCustomProps(left, right, ...
               KeepUniqueProps=keep), 'mergeCustomProps:ScopeConflict')
            testCase.verifyError(@() stacktables(left, right, ...
               KeepUniqueProps=keep), 'mergeCustomProps:ScopeConflict')
            horizontal = right;
            horizontal.Properties.VariableNames = {'other'};
            testCase.verifyError(@() stacktables(left, horizontal, ...
               Dimension=2, KeepUniqueProps=keep), ...
               'mergeCustomProps:ScopeConflict')
         end
      end
      function conflictingAndIncompatibleValuesFail(testCase)
         % Unequal shared values and incompatible classes must remain visible.
         left = testMergeCustomProps.withProperty(table(1), ...
            'Scale', 'variable', 10);
         right = testMergeCustomProps.withProperty(table(2), ...
            'Scale', 'variable', 20);
         testCase.verifyError(@() mergeCustomProps(left, right), ...
            'mergeCustomProps:ValueConflict')
         right.Properties.CustomProperties.Scale = single(10);
         testCase.verifyError(@() mergeCustomProps(left, right), ...
            'mergeCustomProps:IncompatibleClasses')
         right.Properties.CustomProperties.Scale = 10;
         returned = mergeCustomProps(left, right);
         testCase.verifyEqual(returned.Scale, 10)
         left.Properties.CustomProperties.Scale = NaN;
         returned = mergeCustomProps(left, right);
         testCase.verifyEqual(returned.Scale, 10)
      end
      function standardMissingValuesKeepTheirMeaning(testCase)
         % Missing metadata must preserve classes and associated type metadata.
         values = {single(2), "m", datetime(2020, 1, 1, 'TimeZone', 'UTC'), ...
            hours(2), caldays(2), categorical("yes"), {'m'}};
         expected = {single([2 NaN]), ["m", missing], ...
            [datetime(2020, 1, 1, 'TimeZone', 'UTC'), ...
            NaT('TimeZone', 'UTC')], ...
            hours([2 NaN]), caldays([2 NaN]), categorical(["yes", missing]), ...
            {'m', ''}};
         for k = 1:numel(values)
            left = testMergeCustomProps.withProperty( ...
               table(1, 'VariableNames', {'a'}), ...
               'Units', 'variable', values{k});
            right = table(2, 'VariableNames', {'b'});
            returned = stacktables(left, right, Dimension=2);
            testCase.verifyEqual(returned.Properties.CustomProperties.Units, ...
               expected{k})
         end
      end
      function unsupportedMissingValuesFail(testCase)
         % These classes have no standard missing value.
         values = {int32(2), true, struct('Value', 2), {@sin}};
         for k = 1:numel(values)
            left = testMergeCustomProps.withProperty( ...
               table(1, 'VariableNames', {'a'}), ...
               'Units', 'variable', values{k});
            right = table(2, 'VariableNames', {'b'});
            testCase.verifyError(@() mergeCustomProps(left, right), ...
               'mergeCustomProps:MissingValueUnsupported')
         end
      end
      function emptyContributorsDoNotEraseValues(testCase)
         % Uninitialized metadata must not erase another contributor's value.
         left = addprop(table(1), 'Scale', 'variable');
         right = testMergeCustomProps.withProperty(table(2), ...
            'Scale', 'variable', 17);
         returned = mergeCustomProps(left, right);
         testCase.verifyEqual(returned.Scale, 17)
         returned = mergeCustomProps(right, left);
         testCase.verifyEqual(returned.Scale, 17)
         returned = mergeCustomProps(left, left);
         testCase.verifyEmpty(returned.Scale)
      end
      function emptySchemasPreserveBothScopes(testCase)
         % Empty dimensions must not change declared scope or drop properties.
         for isTime = [false true]
            source = table('Size', [2 0]);
            if isTime
               source = table2timetable(source, 'RowTimes', days([1; 2]));
            end
            source.Properties.DimensionNames{2} = 'scopeProbe';
            source = addprop(source, {'TableValue', 'VariableValue'}, ...
               {'table', 'variable'});
            source.Properties.CustomProperties.TableValue = struct('value', 7);
            returned = stacktables(source, Dimension=2);
            returned.probe = zeros(2, 1);
            returned.Properties.CustomProperties.VariableValue = 9;
            subset = returned(:, []);
            testCase.verifyEmpty( ...
               subset.Properties.CustomProperties.VariableValue)
            testCase.verifyEqual( ...
               subset.Properties.CustomProperties.TableValue, ...
               struct('value', 7))
            returned = stacktables(source([], :), Dimension=2);
            testCase.verifySize(returned, [0 0])
         end
      end
      function preservesInputValuesAndHandles(testCase)
         % Replacing a probe value must not mutate the original handle object.
         payload = containers.Map({'value'}, {73});
         source = addprop(table(1, 'VariableNames', {'a'}), ...
            {'Payload', 'VariablePayload'}, {'table', 'variable'});
         source.Properties.CustomProperties.Payload = payload;
         source.Properties.CustomProperties.VariablePayload = {payload};
         expected = source;
         returned = stacktables(source, Dimension=2);
         testCase.verifyEqual(source, expected)
         testCase.verifyEqual(payload('value'), 73)
         testCase.verifyTrue( ...
            returned.Properties.CustomProperties.Payload == payload)
         testCase.verifyTrue( ...
            returned.Properties.CustomProperties.VariablePayload{1} == payload)
      end
      function retainsTableConversionAndFallback(testCase)
         % Nested tables compose vertically; incompatible values use fallback.
         left = testMergeCustomProps.withProperty(table(1), ...
            'Nested', 'table', table(2, 'VariableNames', {'x'}));
         right = testMergeCustomProps.withProperty(table(2), ...
            'Nested', 'table', table(3, 'VariableNames', {'x'}));
         returned = mergeCustomProps(left, right);
         testCase.verifyEqual(returned.Nested, table([2; 3], ...
            'VariableNames', {'x'}))
         left.Properties.CustomProperties.Nested = 'left';
         right.Properties.CustomProperties.Nested = {'right'};
         returned = mergeCustomProps(left, right);
         testCase.verifyEqual(returned.Nested, ["left"; "right"])
         left.Properties.CustomProperties.Nested = 11;
         right.Properties.CustomProperties.Nested = struct('Value', 2);
         returned = mergeCustomProps(left, right);
         testCase.verifyEqual(returned.Nested, [11; NaN])
      end
      function mergeFalseKeepsNativePolicy(testCase)
         % Disabling explicit merging must preserve the native result's policy.
         left = testMergeCustomProps.withProperty( ...
            table(1, 'VariableNames', {'a'}), 'Source', 'table', "left");
         right = testMergeCustomProps.withProperty( ...
            table(2, 'VariableNames', {'b'}), 'Source', 'table', "right");
         expected = [left, right];
         returned = stacktables(left, right, Dimension=2, ...
            MergeCustomProps=false);
         testCase.verifyEqual(returned, expected)
         returned = stacktables(left, MergeCustomProps=false);
         testCase.verifyEqual(returned.Properties.CustomProperties.Source, ...
            "left")
      end
      function invalidDimensionsAndOrdersFail(testCase)
         % Explicit orders must contain every output name exactly once.
         left = table(1, 2, 'VariableNames', {'a', 'b'});
         orders = {"a", ["a", "a"], ["a", "c"], strings(1, 0)};
         for k = 1:numel(orders)
            testCase.verifyError(@() mergeCustomProps(left, ...
               VariableNames=orders{k}), ...
               'mergeCustomProps:InvalidVariableNames')
         end
         testCase.verifyError(@() mergeCustomProps(left, Dimension=3), ...
            'mergeCustomProps:InvalidDimension')
         testCase.verifyError(@() mergeCustomProps(left, left, Dimension=2), ...
            'mergeCustomProps:DuplicateVariables')
         testCase.verifyError(@() mergeCustomProps(), ...
            'mergeCustomProps:EmptyInput')
      end
      function generatedRowNamesReceiveMissingMetadata(testCase)
         % The duplicate-name fallback column is absent from input metadata.
         left = testMergeCustomProps.withProperty( ...
            table(1, 'VariableNames', {'x'}, 'RowNames', {'same'}), ...
            'Scale', 'variable', 17);
         right = left;
         right.x = 2;
         returned = stacktables(left, right);
         testCase.verifyEqual(returned.x, [1; 2])
         testCase.verifyEqual(returned.rowNames, ["same"; "same"])
         testCase.verifyEqual(returned.Properties.CustomProperties.Scale, ...
            [17 NaN])
      end
      function timetableVariableMetadataKeepsScope(testCase)
         % Timetable conversion must retain name-aligned variable declarations.
         left = testMergeCustomProps.withProperty( ...
            timetable(days(1), 1, 'VariableNames', {'a'}), ...
            'Scale', 'variable', 10);
         right = testMergeCustomProps.withProperty( ...
            timetable(days(1), 2, 'VariableNames', {'b'}), ...
            'Scale', 'variable', 20);
         for dimension = [1 2]
            returned = stacktables(left, right, Dimension=dimension);
            subset = returned(:, {'b', 'a'});
            testCase.verifyEqual(subset.Properties.CustomProperties.Scale, ...
               [20 10])
            subset = returned(:, []);
            testCase.verifyEmpty(subset.Properties.CustomProperties.Scale)
         end
      end
      function completeArbitraryVariableValuesNeedNoMissing(testCase)
         % Fully supplied values need no conversion or missing placeholder.
         values = {int32(2), true, struct('Value', 2), {@sin}};
         for k = 1:numel(values)
            source = testMergeCustomProps.withProperty( ...
               table(1, 'VariableNames', {'a'}), ...
               'Value', 'variable', values{k});
            returned = stacktables(source);
            testCase.verifyEqual(returned.Properties.CustomProperties.Value, ...
               values{k})
            subset = returned(:, []);
            testCase.verifyEmpty(subset.Properties.CustomProperties.Value)
         end
      end
      function largerCompositionRetainsEveryValue(testCase)
         % Larger inputs expose truncation without relying on timing thresholds.
         names = cellstr("v" + (1:40));
         left = testMergeCustomProps.withProperty( ...
            array2table(repmat(1:20, 2000, 1), ...
            'VariableNames', names(1:20)), 'Scale', 'variable', 101:120);
         right = testMergeCustomProps.withProperty( ...
            array2table(repmat(21:40, 2000, 1), ...
            'VariableNames', names(21:40)), 'Scale', 'variable', 121:140);
         returned = stacktables(left, right, Dimension=2);
         expected = repmat(1:40, 2000, 1);
         testCase.verifyEqual(returned{:, :}, expected)
         testCase.verifyEqual(returned.Properties.CustomProperties.Scale, ...
            101:140)
      end
   end
   methods (Static, Access=private)
      function returned = withProperty(input, name, scope, value)
         %WITHPROPERTY Build fixtures with explicitly declared scope.
         returned = addprop(input, name, scope);
         returned.Properties.CustomProperties.(name) = value;
      end
   end
end
