classdef testTimetablereduce < matlab.unittest.TestCase
   %TESTTIMETABLEREDUCE Test timetablereduce and renametimetabletimevar.
   %
   % timetablereduce calls renametimetabletimevar before it reads the row
   % times, so inputs with a time dimension named 'Date' test the rename
   % step. Expected statistics are hand-computed from the data: the mean and
   % sample standard deviation of the non-NaN values, SE = sigma/sqrt(N), and
   % CIL and CIH = mu -/+ PM. Every sample has N < 5, so stderr sets
   % PM = sf*SE, with sf = 1 for alpha = 0.32 and sf = 2 for alpha = 0.05.
   %
   % Property, dimension and single-column regressions cover matfunclib-q9v.

   properties (TestParameter)
      % Row reductions of the shared data. Each case holds the optional
      % timetablereduce arguments and the scale factor sf. An explicit
      % dim = 2 matches the default. alpha = 0.05 doubles the error margin
      % for N < 5.
      rowoptions = struct( ...
         'default', {{{}, 1}}, ...
         'dim2Alpha', {{{2, 'alpha', 0.05}, 2}})
   end

   properties
      % The shared data.
      Date
      TT
   end

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         import matlab.unittest.fixtures.PathFixture

         % Put matfunclib on the path so timetablereduce and its helpers
         % resolve from the repo root without a manual addpath.
         testFile = mfilename("fullpath");
         testFolder = fileparts(testFile);
         libraryFolder = fileparts(testFolder);
         projectFolder = fileparts(libraryFolder);
         testCase.applyFixture(PathFixture(projectFolder, ...
            "IncludingSubfolders", true));
      end

      function makedata(testCase)
         % Store the shared data once. The data use a time dimension named
         % 'Date' so every call renames it.

         % Four times and three sites: row statistics use N = [3; 3; 2; 3].
         testCase.Date = datetime(2020, 1, 1:4)';
         A = [1, 2, 3; 2, 4, 6; NaN, 1, 3; 5, 5, 5];
         testCase.TT = array2timetable(A, 'RowTimes', testCase.Date, ...
            'VariableNames', {'s1', 's2', 's3'});
         testCase.TT.Properties.DimensionNames{1} = 'Date';
      end
   end

   methods (Test)
      function testCopiesUnitsAndContinuity(testCase)
         % Reduced statistics describe the first variable's units and continuity.
         sample = testCase.TT;
         sample.Properties.VariableUnits = {'m', 'm', 'm'};
         sample.Properties.VariableContinuity = repmat("continuous", 1, 3);
         for dim = [1, 2]
            returned = timetablereduce(sample, dim);
            testCase.verifyEqual(returned.Properties.VariableUnits, ...
               repmat({'m'}, 1, 6))
            if istimetable(returned)
               testCase.verifyEqual(returned.Properties.VariableContinuity, ...
                  repmat(matlab.tabular.Continuity.continuous, 1, 6))
            end
         end
         sample.Properties.VariableUnits = {};
         returned = timetablereduce(sample);
         testCase.verifyEqual(returned.Properties.VariableContinuity, ...
            repmat(matlab.tabular.Continuity.continuous, 1, 6))
      end
      function testSingleColumnWithoutTime(testCase)
         % A vector with three observations has mean 2 and sample sigma 1.
         sample = timetable(days([0; 1; 2]), [1; 2; 3]);
         returned = timetablereduce(sample, 'keeptime', false);
         testCase.verifyEqual(returned.mu, 2)
         testCase.verifyEqual(returned.sigma, 1)
         testCase.verifyEqual(returned.SE, 1/sqrt(3), 'AbsTol', 1e-12)
         testCase.verifyEqual(returned.Properties.RowTimes, days(1))
      end
      function testRejectsUnsupportedDimension(testCase)
         % Validation must reject dimensions without a defined reduction.
         for dim = {0, 3, 1.5, NaN, [1, 2]}
            testCase.verifyError(@() timetablereduce(testCase.TT, dim{1}), ...
               'MATLAB:InputParser:ArgumentFailedValidation')
         end
      end
      function testRenameHelperRenamesTimeDimension(testCase)
         % A timetable or table whose first dimension name is not 'Time'
         % gets the name 'Time'; the row times and variables stay the same.
         T = table([1; 2], 'VariableNames', {'x'});
         dims_expected = {'Time', 'Variables'};
         rowtimes_expected = testCase.Date;
         vars_expected = {'s1', 's2', 's3'};

         returned = renametimetabletimevar(testCase.TT);
         testCase.verifyEqual(returned.Properties.DimensionNames, ...
            dims_expected)
         testCase.verifyEqual(returned.Properties.RowTimes, ...
            rowtimes_expected)
         testCase.verifyEqual(returned.Properties.VariableNames, ...
            vars_expected)

         table_returned = renametimetabletimevar(T);
         testCase.verifyEqual(table_returned.Properties.DimensionNames, ...
            dims_expected)
      end

      function testRenameHelperKeepsTimeDimension(testCase)
         % renametimetabletimevar returns a timetable unchanged when its first
         % dimension name is 'Time'.
         Time = testCase.Date;
         x = [1; 2; 3; 4];
         TTtime = timetable(Time, x);
         expected = TTtime;

         returned = renametimetabletimevar(TTtime);
         testCase.verifyEqual(returned, expected)
      end

      function testReduceRows(testCase, rowoptions)
         % dim = 2 (the default) reduces across sites at each time. The
         % output timetable uses 'Time' and keeps the input row times.
         [args, sf] = rowoptions{:};
         dims_expected = {'Time', 'Variables'};
         rowtimes_expected = testCase.Date;
         vars_expected = {'mu', 'sigma', 'SE', 'CIL', 'CIH', 'PM'};
         mu_expected = [2; 4; 2; 5];
         sigma_expected = [1; 2; sqrt(2); 0];
         N_expected = [3; 3; 2; 3];

         returned = testCase.verifyWarningFree( ...
            @() timetablereduce(testCase.TT, args{:}));

         testCase.verifyEqual(returned.Properties.DimensionNames, ...
            dims_expected)
         testCase.verifyEqual(returned.Properties.RowTimes, ...
            rowtimes_expected)
         testCase.verifyEqual(returned.Properties.VariableNames, ...
            vars_expected)
         verifystats(testCase, returned, mu_expected, sigma_expected, ...
            N_expected, sf)
      end

      function testReduceColumns(testCase)
         % dim = 1 reduces each variable over time and returns a table with
         % one row per input variable. Four variables over three times keep
         % the transposed array taller than wide, so stderr does not warn.
         dates = datetime(2020, 1, 1:3)';
         B = [1, 2, 3, 4; 2, 4, 6, 8; 3, 3, 3, NaN];
         varnames = {'a', 'b', 'c', 'd'};
         TB = array2timetable(B, 'RowTimes', dates, ...
            'VariableNames', varnames);
         TB.Properties.DimensionNames{1} = 'Date';
         rownames_expected = varnames';
         mu_expected = [2; 3; 4; 6];
         sigma_expected = [1; 1; sqrt(3); sqrt(8)];
         N_expected = [3; 3; 3; 2];
         sf = 1;

         returned = testCase.verifyWarningFree( ...
            @() timetablereduce(TB, 1));

         testCase.verifyClass(returned, 'table')
         testCase.verifyEqual(returned.Properties.RowNames, ...
            rownames_expected)
         verifystats(testCase, returned, mu_expected, sigma_expected, ...
            N_expected, sf)
      end

      function testSingleColumnKeepTime(testCase)
         % One column with keeptime = true returns the data as 'mu' and
         % fills the other statistics with NaN, so table headers stay
         % consistent.
         T1 = testCase.TT(:, 1);
         % Placeholder statistics retain the input metadata and row times.
         T1.Properties.VariableUnits = {'m'};
         T1.Properties.VariableContinuity = "continuous";
         dims_expected = {'Time', 'Variables'};
         vars_expected = {'mu', 'SE', 'CI', 'PM', 'sigma'};
         units_expected = {'m', 'm', 'm', 'm', 'm'};
         continuity_expected = repmat( ...
            matlab.tabular.Continuity.continuous, 1, 5);
         mu_expected = [1; 2; NaN; 5];
         nan_expected = NaN(4, 1);

         returned = timetablereduce(T1, 'keeptime', true);

         testCase.verifyEqual(returned.Properties.DimensionNames, ...
            dims_expected)
         testCase.verifyEqual(returned.Properties.VariableNames, ...
            vars_expected)
         testCase.verifyEqual(returned.Properties.RowTimes, testCase.Date)
         testCase.verifyEqual(returned.Properties.VariableUnits, ...
            units_expected)
         testCase.verifyEqual(returned.Properties.VariableContinuity, ...
            continuity_expected)
         testCase.verifyEqual(returned.mu, mu_expected)
         testCase.verifyEqual(returned.SE, nan_expected)
         testCase.verifyEqual(returned.CI, nan_expected)
         testCase.verifyEqual(returned.PM, nan_expected)
         testCase.verifyEqual(returned.sigma, nan_expected)
      end

      function testInputValidation(testCase)
         % The input parser rejects a non-timetable input and a non-logical
         % keeptime value.
         errid = 'MATLAB:InputParser:ArgumentFailedValidation';

         testCase.verifyError(@() timetablereduce([1, 2; 3, 4]), errid)
         testCase.verifyError(@() timetablereduce(testCase.TT, ...
            'keeptime', 1), errid)
      end
   end
end

function verifystats(testCase, NewData, mu_expected, sigma_expected, ...
      N_expected, sf)
   % Shared check: the reduced statistics match the hand-computed mean,
   % standard deviation, and sample count with scale factor sf. The
   % tolerance covers floating-point rounding only.
   tol = 1e-12;
   SE_expected = sigma_expected./sqrt(N_expected);
   PM_expected = sf*SE_expected;
   CIL_expected = mu_expected - PM_expected;
   CIH_expected = mu_expected + PM_expected;

   testCase.verifyEqual(NewData.mu, mu_expected, 'AbsTol', tol)
   testCase.verifyEqual(NewData.sigma, sigma_expected, 'AbsTol', tol)
   testCase.verifyEqual(NewData.SE, SE_expected, 'AbsTol', tol)
   testCase.verifyEqual(NewData.PM, PM_expected, 'AbsTol', tol)
   testCase.verifyEqual(NewData.CIL, CIL_expected, 'AbsTol', tol)
   testCase.verifyEqual(NewData.CIH, CIH_expected, 'AbsTol', tol)
end
