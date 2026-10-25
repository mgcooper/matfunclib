classdef testRoundpartsInfeasibleBinAward < matlab.unittest.TestCase
   %TESTROUNDPARTSINFEASIBLEBINAWARD Check impossible and feasible bin awards.

   methods (TestClassSetup)
      function addLibraryToPath(testCase)
         %ADDLIBRARYTOPATH Resolve roundparts from this suite's own library.
         import matlab.unittest.fixtures.PathFixture
         folder = fileparts(fileparts(mfilename('fullpath')));
         testCase.applyFixture(PathFixture(folder));
      end
   end

   methods (Test)
      function testBinnedAdamsRejectsEmptyBinAward(testCase)
         % The empty second bin cannot distribute its selected award of -1.
         callback = @() roundparts([0.5; 2.5], 'Adams', sum=3, ...
            binedges=[0; 1; 2; 3]);
         testCase.verifyInfeasibleBinAward(callback, 2);
      end

      function testBinnedAdamsRejectsZeroWeightBinAward(testCase)
         % The first bin has a member but no weight to distribute its award.
         callback = @() roundparts([0; 2.2; 7.8], 'Adams', sum=10, ...
            binedges=[-1; 1; 3; 10]);
         testCase.verifyInfeasibleBinAward(callback, 1);
      end

      function testBinnedZeroAwardEmptyBinRemainsFeasible(testCase)
         % A zero award permits the empty interior bin under the method.
         expected = [1; 3];
         returned = roundparts([1; 3], 'Adams', sum=4, ...
            binedges=[0; 2; 3; 4]);
         testCase.verifyEqual(returned, expected);

         % Hamilton leaves the empty bin at zero for the original input.
         expected = [1; 2];
         returned = roundparts([0.5; 2.5], 'Hamilton', sum=3, ...
            binedges=[0; 1; 2; 3]);
         testCase.verifyEqual(returned, expected);
      end

      function testBinnedZeroAwardZeroWeightBinRemainsFeasible(testCase)
         % A zero-weight member remains valid when its bin receives zero.
         expected = [0; 2; 8];
         returned = roundparts([0; 2; 8], 'Adams', sum=10, ...
            binedges=[-1; 1; 3; 10]);
         testCase.verifyEqual(returned, expected);

         % Hamilton gives the original zero-weight input a feasible award.
         expected = [0; 2; 8];
         returned = roundparts([0; 2.2; 7.8], 'Hamilton', sum=10, ...
            binedges=[-1; 1; 3; 10]);
         testCase.verifyEqual(returned, expected);
      end
   end

   methods (Access = private)
      function verifyInfeasibleBinAward(testCase, callback, expectedBin)
         % Check the error and numeric payload without fixing punctuation.
         expected = struct('identifier', 'roundparts:InfeasibleBinAward', ...
            'award', 'award -1', 'bin', sprintf('bin %d', expectedBin), ...
            'reason', 'zero total weight');
         returned = [];
         try
            callback();
         catch exception
            returned = exception;
         end
         testCase.verifyTrue(isa(returned, 'MException'), ...
            'An infeasible bin award must raise an error.');
         if isa(returned, 'MException')
            testCase.verifyEqual(returned.identifier, expected.identifier);
            testCase.verifySubstring(returned.message, expected.award);
            testCase.verifySubstring(returned.message, expected.bin);
            testCase.verifySubstring(returned.message, expected.reason);
         end
      end
   end
end
