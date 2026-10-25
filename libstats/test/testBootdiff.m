classdef testBootdiff < matlab.unittest.TestCase
   %TESTBOOTDIFF Signed percentile intervals and null comparisons.

   methods (TestClassSetup)
      function addLibrary(testCase)
         % Exercise the public helper without a user startup file.
         import matlab.unittest.fixtures.PathFixture
         root = fileparts(fileparts(mfilename('fullpath')));
         testCase.applyFixture(PathFixture(root));
      end
   end

   methods (TestMethodSetup)
      function preserveRandomState(testCase)
         % Fixed draws make regressions repeatable without changing later tests.
         state = rng;
         testCase.addTeardown(@rng, state);
         rng(17)
      end
   end

   methods (Test)
      function testSignedConstantIntervals(testCase)
         % The second and third populations differ from the reference by +/-5.
         returned = bootdiff({zeros(1, 12), 5*ones(1, 12), ...
            -5*ones(1, 12)}, 200);
         expected = [5, -5];
         testCase.verifyEqual(returned.median_diff, expected)
         testCase.verifyEqual(returned.CI_lower, expected)
         testCase.verifyEqual(returned.CI_upper, expected)
         testCase.verifyEqual(returned.h_bootdiff, [true, true])
      end

      function testIdenticalConstantsAreNotSignificant(testCase)
         % A degenerate null distribution has exactly one possible difference.
         returned = bootdiff({ones(1, 12), ones(1, 12)}, 100);
         expected = 0;
         testCase.verifyEqual(returned.median_diff, expected)
         testCase.verifyEqual(returned.CI_lower, expected)
         testCase.verifyEqual(returned.CI_upper, expected)
         testCase.verifyFalse(returned.h_bootdiff)
      end

      function testMostIndependentNullSamplesRetainZero(testCase)
         % Independent draws from one population must not produce near-universal
         % positives. Absolute differences would make these intervals positive.
         returned = false(1, 20);
         for k = 1:numel(returned)
            comparison = bootdiff({randn(1, 80), randn(1, 80)}, 1000);
            returned(k) = comparison.h_bootdiff;
         end
         expected = 4;
         testCase.verifyLessThanOrEqual(nnz(returned), expected)
      end

      function testExplicitDrawCounts(testCase)
         % One draw selects a data value; two draws can also produce the midpoint.
         data = {[0, 10], [100, 200]};
         returned = bootdiff(data, 200, 0.05, 1);
         expected = [0; 10];
         testCase.verifyEqual(unique(returned.boot_medians(:, 1)), expected)
         expected = [100; 200];
         testCase.verifyEqual(unique(returned.boot_medians(:, 2)), expected)

         % Per-dataset counts must preserve the first dataset's single draws.
         returned = bootdiff(data, 200, 0.05, [1, 2]);
         expected = [0; 10];
         testCase.verifyEqual(unique(returned.boot_medians(:, 1)), expected)
         expected = [100; 150; 200];
         testCase.verifyEqual(unique(returned.boot_medians(:, 2)), expected)
      end
   end
end
