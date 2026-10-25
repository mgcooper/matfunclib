classdef testToDatetime < matlab.unittest.TestCase
   %TESTTODATETIME Report conversion types and preserve failed inputs.

   properties (TestParameter)
      dateYear = {0, 1000, 2022}
   end

   methods (TestClassSetup)
      function addProject(testCase)
         % Resolve conversion dependencies from this checkout.
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root, ...
            'IncludingSubfolders', true));
      end
   end

   methods (Test)
      function serialDateCases(testCase, dateYear)
         % Retain the legacy year-zero, medieval and modern serial-date cases.
         expected = datetime(dateYear, 1, 1);
         serialDate = convertTo(expected, 'datenum');
         [returned, success, datatype] = todatetime(serialDate);
         testCase.verifyEqual(returned, expected);
         testCase.verifyTrue(success);
         testCase.verifyEqual(datatype, 'datenum');
      end

      function calendarDateCases(testCase, dateYear)
         % The ambiguous 101 input retains the historical serial-date default.
         value = dateYear*10000 + 101;
         if dateYear == 0
            expected = datetime(101, 'ConvertFrom', 'datenum');
            expectedType = 'datenum';
         else
            expected = datetime(dateYear, 1, 1);
            expectedType = 'yyyymmdd';
         end
         [returned, success, datatype] = todatetime(value);
         testCase.verifyEqual(returned, expected);
         testCase.verifyTrue(success);
         testCase.verifyEqual(datatype, expectedType);
      end

      function plainTextFallbackReportsDatetime(testCase)
         % Text cannot use ConvertFrom, but its plain conversion has provenance.
         [returned, success, datatype] = todatetime({'2026-10-22'});
         expected = datetime(2026, 10, 22);
         testCase.verifyEqual(returned, expected);
         testCase.verifyTrue(success);
         testCase.verifyEqual(datatype, 'datetime');
      end

      function explicitConversionReportsSelectedType(testCase)
         % The Unix epoch has an independent calendar expectation.
         [returned, success, datatype] = todatetime(0, 'posixtime');
         expected = datetime(1970, 1, 1);
         testCase.verifyEqual(returned, expected);
         testCase.verifyTrue(success);
         testCase.verifyEqual(datatype, 'posixtime');
      end

      function failedCellTextPreservesInput(testCase)
         % Failed coercion must not replace the caller's cell array with strings.
         expected = {'not-a-date', 'also-not-a-date'};
         [returned, success, datatype] = testCase.verifyWarning( ...
            @() todatetime(expected), ...
            'MATFUNCLIB:libtime:convertToDatetimeFailed');
         testCase.verifyEqual(returned, expected);
         testCase.verifyFalse(success);
         testCase.verifyEqual(datatype, 'none');
      end

      function failedNumericPreservesInput(testCase)
         % Complex values cannot represent any of the supported date formats.
         expected = [1+2i, 3+4i];
         [returned, success, datatype] = testCase.verifyWarning( ...
            @() todatetime(expected), ...
            'MATFUNCLIB:libtime:convertToDatetimeFailed');
         testCase.verifyEqual(returned, expected);
         testCase.verifyFalse(success);
         testCase.verifyEqual(datatype, 'none');
      end
   end
end
