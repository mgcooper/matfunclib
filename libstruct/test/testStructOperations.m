classdef testStructOperations < matlab.unittest.TestCase
   %TESTSTRUCTOPERATIONS Protect field selection, renaming and composition.
   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve helpers from this checkout without user-path dependencies.
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
            root, 'IncludingSubfolders', true));
      end
   end
   methods (Test)
      function removalPreservesShapeAndValues(testCase)
         % Native field removal preserves heterogeneous values and array shape.
         S = reshape(struct('a', {1, [2; 3], {}, "four"}, ...
            'b', {true, false, true, false}), 2, 2);
         expected = rmfield(S, 'b');
         returned = rmstructfields(S, ["b", "missing"]);
         testCase.verifyEqual(returned, expected)
         returned = rmstructfields(S, 'a', 'keep');
         testCase.verifyEqual(returned, expected)
         expected = rmfield(S, {'a', 'b'});
         returned = rmstructfields(S, {}, 'keep');
         testCase.verifyEqual(returned, expected)
      end
      function removalHandlesScalarAndEmpty(testCase)
         % Empty struct arrays retain their dimensions after selecting fields.
         S = struct('a', {{1, 2}}, 'b', [3; 4]);
         expected = rmfield(S, 'b');
         returned = rmstructfields(S, 'b');
         testCase.verifyEqual(returned, expected)
         S = repmat(S, 0, 3);
         expected = rmfield(S, 'b');
         returned = rmstructfields(S, 'b');
         testCase.verifyEqual(returned, expected)
         testCase.verifyError(@() rmstructfields(1, 'x'), ...
            'MATLAB:rmstructfields:invalidType')
      end
      function renamePreservesArrayFields(testCase)
         % Geostruct consumers require arrays with vector and cell values.
         S = reshape(struct('X', {[1, 2], {3, 4}, [], 5}, ...
            'Y', {6, 7, 8, 9}), 2, 2);
         expected = reshape(struct('Lon', {[1, 2], {3, 4}, [], 5}, ...
            'Lat', {6, 7, 8, 9}), 2, 2);
         returned = renamestructfields(S, {'X', 'Y'}, {'Lon', 'Lat'});
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(fieldnames(returned), {'Lon'; 'Lat'})
      end
      function renameKeepsSequentialOverwriteBehavior(testCase)
         % Existing destination fields receive the source value.
         S = struct('a', {{1, 2}}, 'b', 3, 'c', false);
         expected = struct('b', {{1, 2}}, 'c', false);
         returned = renamestructfields(S, 'a', 'b');
         testCase.verifyEqual(returned, expected)
         returned = renamestructfields(S, 'missing', 'new');
         testCase.verifyEqual(returned, S)
         returned = renamestructfields(repmat(S, 0, 2), 'a', 'new');
         testCase.verifyEqual(size(returned), [0, 2])
         testCase.verifyEqual(fieldnames(returned), {'new'; 'b'; 'c'})
      end
      function flattenPropagatesDelimiter(testCase)
         % Every nesting level must use the caller's chosen delimiter.
         S = struct('a', 1, 'child', struct('leaf', {{2, 3}}, ...
            'nested', struct('value', 4)));
         expected = struct('a', 1, 'child__leaf', {{2, 3}}, ...
            'child__nested__value', 4);
         returned = flattenstruct(S, '__');
         testCase.verifyEqual(returned, expected)
      end
      function rowVectorPreservesComplexValues(testCase)
         % Reorienting data must not conjugate complex values.
         S = struct('a', [1+2i; 3-4i], 'b', 5i);
         expected = [1+2i, 3-4i, 5i];
         returned = struct2vec(S, {'a', 'b'}, 'row');
         testCase.verifyEqual(returned, expected)
      end
      function compositionAndCommonFieldIndices(testCase)
         % Preserve the genuine concatenation and commonfields examples.
         first = struct('a', [1; 2], 'b', {{'dog'; 'cat'}});
         second = struct('a', 3, 'b', {{'fish'}});
         expected = struct('a', [1; 2; 3], 'b', {{'dog'; 'cat'; 'fish'}});
         returned = catstructfields(first, second);
         testCase.verifyEqual(returned, expected)
         [returned, i1, i2, i3] = commonfields(struct('a', 1, 'b', 2, ...
            'c', 3), struct('b', 4, 'c', 5, 'd', 6), ...
            struct('c', 7, 'd', 8, 'e', 9));
         testCase.verifyEqual(returned, {'c'})
         testCase.verifyEqual(i1, [0; 0; 1])
         testCase.verifyEqual(i2, [0; 1; 0])
         testCase.verifyEqual(i3, [1; 0; 0])
      end
      function addFieldsDistributesValues(testCase)
         % Each element receives one value rather than the whole vector.
         S = struct('a', {1, 2, 3});
         expected = struct('a', {1, 2, 3}, 'b', {4, 5, 6});
         returned = addstructfields(S, [4, 5, 6], ...
            'newfieldnames', 'b');
         testCase.verifyEqual(returned, expected)
      end
      function mergeKeepsFirstValuesForArrays(testCase)
         % Struct arrays keep the S value of each common field, as the help
         % text states.
         import matlab.unittest.constraints.IssuesWarnings
         S = struct("a", {1; 2});
         T = struct("a", {9; 8}, "b", {3; 4});
         expected = struct("a", {1; 2}, "b", {3; 4});
         returned = testCase.verifyWarning(@() mergestructs(S, T), ...
            "mergestructs:commonfield");
         testCase.verifyEqual(returned, expected)
         testCase.verifySize(returned, [2, 1])

         % Each common field warns once, not once per merge helper.
         testCase.verifyThat(@() mergestructs(S, T), IssuesWarnings( ...
            {'mergestructs:commonfield'}, 'RespectingCount', true))
      end
      function mergeScalarKeepsFirstAndCellValues(testCase)
         % Scalar inputs keep S values and add cell-valued fields unchanged.
         S = struct('a', 1);
         T = struct('a', 9, 'c', {{1, 'x'}});
         expected = struct('a', 1, 'c', {{1, 'x'}});
         returned = testCase.verifyWarning(@() mergestructs(S, T), ...
            'mergestructs:commonfield');
         testCase.verifyEqual(returned, expected)
      end
      function mergeRejectsNonStructInputs(testCase)
         % The class guard, which Octave also reaches, rejects non-structs.
         testCase.verifyError(@() mergestructs(1, struct('a', 1)), ...
            'mergestructs:invalidType')
         testCase.verifyError(@() mergestructs(struct('a', 1), {1}), ...
            'mergestructs:invalidType')
      end
      function mergeArraysUnderOctave(testCase)
         % Octave gives struct assignment errors no identifier, so the
         % array merge must not depend on one. A child octave-cli runs the
         % same case as mergeKeepsFirstValuesForArrays.
         [status, out] = system("command -v octave-cli");
         exe = strtrim(string(out));
         testCase.assumeTrue(status == 0 && strlength(exe) > 0, ...
            "octave-cli is not installed, so the Octave merge cannot run")

         % The child prints each result and a marker after the last one.
         folder = testCase.applyFixture( ...
            matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
         script = [ ...
            "S = struct('a', {1; 2});"; ...
            "T = struct('a', {9; 8}, 'b', {3; 4});"; ...
            "R = mergestructs(S, T);"; ...
            "printf('size=%s\n', mat2str(size(R)));"; ...
            "printf('a=%s\n', mat2str([R.a]'));"; ...
            "printf('b=%s\n', mat2str([R.b]'));"; ...
            "printf('child_done\n');"];
         scriptFile = fullfile(folder, "child.m");
         writelines(script, scriptFile)

         % Warnings are off because the common field warns by design.
         libstruct = fileparts(fileparts(mfilename('fullpath')));
         command = """" + exe + """ --norc --eval ""addpath('" ...
            + libstruct + "'); warning('off', 'all'); source('" ...
            + scriptFile + "')""";
         [status, out] = system(command);
         out = string(out);

         % A child that failed after printing a marker has still failed.
         testCase.assertEqual(status, 0, ...
            "octave-cli exited " + status + ": " + out)
         testCase.assertSubstring(out, "child_done", out)
         testCase.verifySubstring(out, "size=[2 1]", out)
         testCase.verifySubstring(out, "a=[1;2]", out)
         testCase.verifySubstring(out, "b=[3;4]", out)
      end
   end
end
