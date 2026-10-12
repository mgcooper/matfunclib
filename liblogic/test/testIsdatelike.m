classdef testIsdatelike < matlab.unittest.TestCase
   %TESTISDATELIKE Protect date arrays, explicit conversion and validator use.

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve the predicate and real validator from this repository.
         import matlab.unittest.fixtures.PathFixture
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(PathFixture(root, IncludingSubfolders=true));
      end
   end

   methods (Test)
      function numericDatesAndShapes(testCase)
         % Fixed serial dates remain recognizable in rows, columns and matrices.
         values = {730486, single(730486), int16(100), ...
            [730486, 730487], [730486; 730487], repmat(730486, 2, 2)};
         for k = 1:numel(values)
            [returned, kind] = isdatelike(values{k});
            expected = true;
            testCase.verifyEqual(returned, expected)
            testCase.verifyEqual(kind, 'datenum')
         end
         testCase.verifyTrue(isdatelike(20000101))
      end

      function nativeDates(testCase)
         % Native date and duration values include NaT and empty datetime arrays.
         values = {datetime(2000, 1, [1, 2]), NaT, datetime.empty, ...
            repmat(NaT, 2, 2), ...
            days([1, 2]), calmonths(1)};
         kinds = {'datetime', 'datetime', 'datetime', 'datetime', ...
            'duration', 'calendarDuration'};
         for k = 1:numel(values)
            [returned, kind] = isdatelike(values{k});
            expected = true;
            testCase.verifyEqual(returned, expected)
            testCase.verifyEqual(kind, kinds{k})
         end
      end

      function explicitConversionType(testCase)
         % The requested representation must reach the existing converter.
         kinds = {'datenum', 'posixtime', 'excel'};
         for k = 1:numel(kinds)
            [returned, kind] = isdatelike(1, kinds{k});
            expected = true;
            testCase.verifyEqual(returned, expected)
            testCase.verifyEqual(kind, kinds{k})
         end
         % Reject unknown types without tying the check to a helper's name.
         returned = '';
         try
            isdatelike(1, 'not-a-date-type');
         catch exception
            returned = exception.identifier;
         end
         testCase.verifyMatches(returned, 'unrecognizedStringChoice$')
      end

      function rejectsUnsupportedValues(testCase)
         % Nonfinite numerics and non-date containers are not valid dates.
         values = {NaN, Inf, [730486, Inf], false, struct(), {730486}};
         for k = 1:numel(values)
            [returned, kind] = isdatelike(values{k});
            expected = false;
            testCase.verifyEqual(returned, expected)
            testCase.verifyEqual(kind, 'none')
         end
      end

      function validatorConsumer(testCase)
         % Matrix input must work through the public argument validator.
         testCase.verifyWarningFree(@() mustBeDateLike(repmat(730486, 2, 2)))
         testCase.verifyError(@() mustBeDateLike(Inf), ...
            'custom:validators:mustBeDateLike')
      end

      function argumentCount(testCase)
         % Keep the predicate's supported one-or-two-input interface.
         testCase.verifyError(@() isdatelike(), 'MATLAB:narginchk:notEnoughInputs')
         testCase.verifyError(@() isdatelike(1, 2, 3), ...
            'MATLAB:narginchk:tooManyInputs')
      end
   end
end
