classdef testSetnanIndices < matlab.unittest.TestCase
   %TESTSETNANINDICES Protect the indexed assignment used by stderr.
   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve setnan and stderr from the isolated checkout.
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
            root, 'IncludingSubfolders', true));
      end
   end
   methods (Test)
      function scalarFalseMaskWithEmptyPlaceholder(testCase)
         % No indices selected must preserve a scalar standard error.
         expected = 2;
         returned = setnan(2, [], false);
         testCase.verifyEqual(returned, expected)
         returned = setnan(2, [], true);
         testCase.verifyEqual(returned, NaN)
      end
      function masksPreserveUnselectedValues(testCase)
         % Row and column masks affect only the specified observations.
         data = [1, 2; 3, 4];
         expected = [NaN, NaN; 3, 4];
         returned = setnan(data, [], [true; false]);
         testCase.verifyEqual(returned, expected)
         expected = [1, NaN; 3, NaN];
         returned = setnan(data, [], [false, true]);
         testCase.verifyEqual(returned, expected)
         returned = setnan(data, 4);
         testCase.verifyEqual(returned, [1, 2; 3, NaN])
      end
      function standardErrorUsesScalarMask(testCase)
         % Three values have sample sigma 1 and standard error 1/sqrt(3).
         expected = 1/sqrt(3);
         returned = stderr([1; 2; 3], 'alpha', 0.32);
         testCase.verifyEqual(returned, expected, 'AbsTol', 1e-12)
      end
   end
end
