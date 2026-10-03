classdef testVarargin2struct < matlab.unittest.TestCase
   %TESTVARARGIN2STRUCT Check pair conversion and parseparampairs callers.

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         %ADDPROJECTTOPATH Resolve the converter and its tracked dependencies.
         import matlab.unittest.fixtures.PathFixture

         % A path fixture restores the caller's path after this suite.
         projectFolder = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(PathFixture(projectFolder, ...
            'IncludingSubfolders', true));
      end
   end

   methods (Test)
      function testMixedTextNames(testCase)
         %TESTMIXEDTEXTNAMES Accept both supported text representations.
         returned = varargin2struct({'First', 11, "Second", 22});
         expected = struct('First', 11, 'Second', 22);
         testCase.verifyEqual(returned, expected);
      end

      function testInvalidIdentifiersKeepNativeError(testCase)
         %TESTINVALIDIDENTIFIERSKEEPNATIVEERROR Keep cell2struct's name checks.
         invalidNames = {'a field name', "1st-option"};
         for name = invalidNames
            % Both text shapes pass type validation but fail native name checks.
            testCase.verifyError(@() varargin2struct({name{1}, 11}), ...
               'MATLAB:Cell2Struct:InvalidFieldName');
         end
      end

      function testValuesKeepTheirTypesAndShapes(testCase)
         %TESTVALUESKEEPTHEIRTYPESANDSHAPES Prevent cell expansion or conversion.
         pairs = {'Payload', {1, 2}, 'Grid', [1 2 3; 4 5 6], ...
            'Text', "string payload"};
         returned = varargin2struct(pairs);
         testCase.verifySize(returned, [1 1]);
         returned = {returned.Payload, returned.Grid, returned.Text};
         expected = {{1, 2}, [1 2 3; 4 5 6], "string payload"};
         testCase.verifyEqual(returned, expected);
      end

      function testZeroByZeroInputKeepsDefaults(testCase)
         %TESTZEROBYZEROINPUTKEEPSDEFAULTS Cover the empty shape from callers.
         expected = struct('dryrun', true, 'Payload', {{'x', 2}});
         returned = varargin2struct(cell(0, 0), Defaults = expected);
         testCase.verifyEqual(returned, expected);
      end

      function testEmptyRowKeepsDefaults(testCase)
         %TESTEMPTYROWKEEPSDEFAULTS Keep supplied values without any pairs.
         expected = struct('dryrun', true, 'Payload', {{'x', 2}});
         returned = varargin2struct(cell(1, 0), Defaults = expected);
         testCase.verifyEqual(returned, expected);
      end

      function testEmptyInputReturnsScalarStruct(testCase)
         %TESTEMPTYINPUTRETURNSSCALARSTRUCT Preserve empty removed-pair output.
         returned = varargin2struct(cell(0, 0));
         expected = struct();
         testCase.verifyEqual(returned, expected);
         testCase.verifySize(returned, [1 1]);
      end

      function testPairsOverrideDefaults(testCase)
         %TESTPAIRSOVERRIDEDEFAULTS Keep defaults only for omitted fields.
         % Turn overlap warnings into errors without changing later tests.
         warningState = warning('query', 'mergestructs:commonfield');
         cleanup = onCleanup(@() warning(warningState));
         warning('error', 'mergestructs:commonfield');

         % A supplied field must override its default without any warning.
         defaults = struct('dryrun', true, 'Keep', 7);
         returned = testCase.verifyWarningFree( ...
            @() varargin2struct({'dryrun', false, 'Extra', 9}, ...
            Defaults = defaults));
         testCase.verifyNumElements(fieldnames(returned), 3);
         returned = {returned.dryrun, returned.Keep, returned.Extra, defaults};
         expected = {false, 7, 9, struct('dryrun', true, 'Keep', 7)};
         testCase.verifyEqual(returned, expected);
      end

      function testOddTailIsDiscarded(testCase)
         %TESTODDTAILISDISCARDED Preserve the documented unmatched-name rule.
         returned = varargin2struct({'First', 11, 'Trailing'});
         expected = struct('First', 11);
         testCase.verifyEqual(returned, expected);
      end

      function testOnlyTrailingNameKeepsDefaults(testCase)
         %TESTONLYTRAILINGNAMEKEEPSDEFAULTS Discarding a name must keep defaults.
         expected = struct('dryrun', true);
         returned = varargin2struct({'dryrun'}, Defaults = expected);
         testCase.verifyEqual(returned, expected);
      end

      function testDuplicateNamesErrorByDefault(testCase)
         %TESTDUPLICATENAMESERRORBYDEFAULT Preserve cell2struct's named error.
         testCase.verifyError(@() varargin2struct({'A', 1, 'A', 2}), ...
            'MATLAB:DuplicateFieldName');
      end

      function testMixedTextDuplicatesError(testCase)
         %TESTMIXEDTEXTDUPLICATESERROR Normalize text names before comparison.
         testCase.verifyError(@() varargin2struct({'A', 1, "A", 2}), ...
            'MATLAB:DuplicateFieldName');
      end

      function testLastDuplicateWins(testCase)
         %TESTLASTDUPLICATEWINS Keep the last value without fixing field order.
         returned = varargin2struct({'A', 1, 'B', 3, "A", {4, 5}}, ...
            OnDuplicate = "last");
         testCase.verifyNumElements(fieldnames(returned), 2);
         returned = {returned.A, returned.B};
         expected = {{4, 5}, 3};
         testCase.verifyEqual(returned, expected);
      end

      function testLastDuplicateOverridesDefault(testCase)
         %TESTLASTDUPLICATEOVERRIDESDEFAULT Apply both options to one input.
         defaults = struct('A', 0, 'Keep', 7);
         returned = testCase.verifyWarningFree( ...
            @() varargin2struct({'A', 1, "A", 2}, ...
            Defaults = defaults, OnDuplicate = "last"));
         testCase.verifyNumElements(fieldnames(returned), 2);
         returned = {returned.A, returned.Keep};
         expected = {2, 7};
         testCase.verifyEqual(returned, expected);
      end

      function testNamesRemainCaseSensitive(testCase)
         %TESTNAMESREMAINCASESENSITIVE Preserve MATLAB's distinct field names.
         returned = varargin2struct({'A', 1, 'a', 2});
         expected = struct('A', 1, 'a', 2);
         testCase.verifyEqual(returned, expected);
      end

      function testInvalidNamesHaveNamedError(testCase)
         %TESTINVALIDNAMESHAVENAMEDERROR Reject unsupported name types and shapes.
         invalidNames = {42, {'A'}, ['A'; 'B'], ["A", "B"], ''};
         for name = invalidNames
            % Each invalid name occupies a complete pair, so none is a tail.
            testCase.verifyError(@() varargin2struct({name{1}, 1}), ...
               'matfunclib:varargin2struct:invalidName');
         end
      end

      function testInvalidDuplicatePolicyErrors(testCase)
         %TESTINVALIDDUPLICATEPOLICYERRORS Reject an unsupported option value.
         testCase.verifyError( ...
            @() varargin2struct({'A', 1}, OnDuplicate = "first"), ...
            'MATLAB:validators:mustBeMember');
      end

      function testNonscalarDefaultsError(testCase)
         %TESTNONSCALARDEFAULTSERROR Require one set of default field values.
         defaults = [struct('A', 1), struct('A', 2)];
         testCase.verifyError( ...
            @() varargin2struct({'B', 3}, Defaults = defaults), ...
            'MATLAB:validation:IncompatibleSize');
      end

      function testParseparampairsConvertsBothOutputs(testCase)
         %TESTPARSEPARAMPAIRSCONVERTSBOTHOUTPUTS Cover the two converted callers.
         [returnedArgs, returnedPairs, returnedCount, returnedRemoved] = ...
            parseparampairs({42, 'Payload', {1, 2}, 'Size', 10}, ...
            'asstruct', 'Size');
         returned = {returnedArgs, returnedPairs, ...
            returnedCount, returnedRemoved};
         expected = {{42}, struct('Payload', {{1, 2}}), 1, struct('Size', 10)};
         testCase.verifyEqual(returned, expected);
      end

      function testParseparampairsEmptyRemovedOutput(testCase)
         %TESTPARSEPARAMPAIRSEMPTYREMOVEDOUTPUT Cover no removed names.
         [returnedArgs, returnedPairs, returnedCount, returnedRemoved] = ...
            parseparampairs({42, 'Size', 10}, 'asstruct');
         returned = {returnedArgs, returnedPairs, ...
            returnedCount, returnedRemoved};
         expected = {{42}, struct('Size', 10), 1, struct()};
         testCase.verifyEqual(returned, expected);
      end

      function testParseparampairsAllPairsRemoved(testCase)
         %TESTPARSEPARAMPAIRSALLPAIRSREMOVED Cover an empty retained pair set.
         [returnedArgs, returnedPairs, returnedCount, returnedRemoved] = ...
            parseparampairs({42, 'Size', 10}, 'asstruct', 'Size');
         returned = {returnedArgs, returnedPairs, ...
            returnedCount, returnedRemoved};
         expected = {{42}, struct(), 1, struct('Size', 10)};
         testCase.verifyEqual(returned, expected);
      end

      function testParseparampairsDiscardsOddTail(testCase)
         %TESTPARSEPARAMPAIRSDISCARDSODDTAIL Keep the caller's odd-tail behavior.
         [returnedArgs, returnedPairs] = ...
            parseparampairs({42, 'Size', 10, 'Trailing'}, 'asstruct');
         returned = {returnedArgs, returnedPairs};
         expected = {{42}, struct('Size', 10)};
         testCase.verifyEqual(returned, expected);
      end

      function testParseparampairsCellOutputUnchanged(testCase)
         %TESTPARSEPARAMPAIRSCELLOUTPUTUNCHANGED Leave raw pairs unconverted.
         [returnedArgs, returnedPairs, returnedCount, returnedRemoved] = ...
            parseparampairs({42, 'A', 1, 'A', 2, 'Trailing'}, 'ascell');
         returned = {returnedArgs, returnedPairs, returnedCount};
         expected = {{42}, {'A', 1, 'A', 2, 'Trailing'}, 1};
         testCase.verifyEqual(returned, expected);
         testCase.verifyEmpty(returnedRemoved);
      end
   end
end
