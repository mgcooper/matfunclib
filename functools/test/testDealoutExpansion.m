classdef testDealoutExpansion < matlab.unittest.TestCase
   %TESTDEALOUTEXPANSION Count available expanded values before assigning outputs.

   methods (TestClassSetup)
      function addProject(testCase)
         % Exercise the same helper used by library varargout entry points.
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root, ...
            'IncludingSubfolders', true));
      end
   end

   methods (Test)
      function directAndExpandedValues(testCase)
         % Direct, cell and struct forms must retain their documented ordering.
         [first, second] = dealout(10, 20);
         testCase.verifyEqual({first, second}, {10, 20});
         [first, second] = dealout({10, 20});
         testCase.verifyEqual({first, second}, {10, 20});
         [first, second] = dealout(struct('first', 10, 'second', 20));
         testCase.verifyEqual({first, second}, {10, 20});
         returned = dealout(10, 20);
         expected = 10;
         testCase.verifyEqual(returned, expected);
      end

      function excessDirectValues(testCase)
         % The wrapper requests three outputs rather than verifyError's zero.
         testCase.verifyError(@() requestThree(10, 20), ...
            'custom:dealout:OutputsExceedInputs');
      end

      function excessExpandedCell(testCase)
         % Expansion permits two outputs here, but cannot manufacture a third.
         testCase.verifyError(@() requestThree({10, 20}), ...
            'custom:dealout:OutputsExceedInputs');
      end

      function excessExpandedStruct(testCase)
         % Struct fields count as values rather than one input argument.
         testCase.verifyError(@() requestThree(struct('a', 10, 'b', 20)), ...
            'custom:dealout:OutputsExceedInputs');
      end

      function oneEmptyCellRemainsOneValue(testCase)
         % One requested output retains the existing cell-return warning.
         returned = testCase.verifyWarning(@() dealout({}), ...
            'custom:dealout:ScalarCellInput');
         expected = {};
         testCase.verifyEqual(returned, expected);
      end
   end
end

function requestThree(varargin)
   %REQUESTTHREE Force the output count that triggers the public guard.
   arguments (Repeating)
      varargin
   end

   % Discarding values still requests three outputs from dealout.
   [~, ~, ~] = dealout(varargin{:});
end
