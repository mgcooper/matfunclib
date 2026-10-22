classdef testTableCompletions < matlab.unittest.TestCase
   %TESTTABLECOMPLETIONS Complete nominal labels and numeric ordinal members.

   methods (TestClassSetup)
      function addProject(testCase)
         % The public completion helper uses the shared tabular predicates.
         import matlab.unittest.fixtures.PathFixture
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(PathFixture(root, ...
            'IncludingSubfolders', true));
      end
   end

   methods (Test)
      function testNominalMembers(testCase)
         % Labels retain category order and are returned once, as strings.
         color = categorical({'red'; 'blue'; 'red'}, {'blue', 'red'});
         returned = tablecompletions(table(color), selectby="color");
         expected = ["blue"; "red"];
         testCase.verifyEqual(returned, expected)
      end

      function testOrdinalMembers(testCase)
         % Numeric labels are values, rather than their underlying 1-based codes.
         level = categorical([20; 10; 20], [10, 20], {'10', '20'}, ...
            'Ordinal', true);
         returned = tablecompletions(table(level), selectby="level");
         expected = [10; 20];
         testCase.verifyEqual(returned, expected)
      end

      function testVariableNames(testCase)
         % The ordinary entry returns variable names in table order.
         input = table(1, 2, 'VariableNames', {'first', 'second'});
         returned = tablecompletions(input);
         expected = {'first', 'second'};
         testCase.verifyEqual(returned, expected)
      end
   end
end
