classdef testFigontop < matlab.unittest.TestCase
   %TESTFIGONTOP Verify native figure state and retained input validation.

   properties
      % Each case owns the visible figure required by the public interface.
      Figure
   end

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve the helper from this test's repository.
         import matlab.unittest.fixtures.PathFixture
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(PathFixture(root, IncludingSubfolders=true));
      end
   end

   methods (TestMethodSetup)
      function createFigure(testCase)
         % Explicit normal style avoids changing unrelated docked windows.
         testCase.Figure = figure('Visible', 'on', 'WindowStyle', 'normal');
         testCase.addTeardown(@delete, testCase.Figure);
      end
   end

   methods (Test)
      function togglesAndQueries(testCase)
         % The return describes the old state; an empty flag only queries it.
         returned = figontop(testCase.Figure, true);
         expected = false;
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(testCase.Figure.WindowStyle, 'alwaysontop')
         returned = figontop(testCase.Figure, []);
         expected = true;
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(testCase.Figure.WindowStyle, 'alwaysontop')
         returned = figontop(testCase.Figure, false);
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(testCase.Figure.WindowStyle, 'normal')
      end

      function defaultArguments(testCase)
         % Both defaults enable the current figure and report its old state.
         returned = figontop(testCase.Figure);
         expected = false;
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(testCase.Figure.WindowStyle, 'alwaysontop')
         testCase.Figure.WindowStyle = 'normal';
         set(groot, 'CurrentFigure', testCase.Figure)
         figontop()
         testCase.verifyEqual(testCase.Figure.WindowStyle, 'alwaysontop')
      end

      function rejectsFlagTypes(testCase)
         % Only a logical scalar or an empty query flag is supported.
         values = {1, [true, false], 'true'};
         for k = 1:numel(values)
            testCase.verifyError(@() figontop(testCase.Figure, values{k}), ...
               'figontop:Bad_isOnTop_input')
         end
         testCase.verifyEqual(testCase.Figure.WindowStyle, 'normal')
      end

      function rejectsNonFigureHandles(testCase)
         % Root, axes and handle arrays must not change any window state.
         ax = axes(testCase.Figure);
         values = {0, ax, [testCase.Figure, testCase.Figure]};
         for k = 1:numel(values)
            testCase.verifyError(@() figontop(values{k}, true), ...
               'figontop:Bad_figureHandle_input')
         end
      end

      function rejectsInvisibleFigure(testCase)
         % Keep the documented visibility precondition and its identifier.
         testCase.Figure.Visible = 'off';
         testCase.verifyError(@() figontop(testCase.Figure, true), ...
            'figontop:FigInisible')
      end

      function rejectsModalFigure(testCase)
         % A modal window must retain its caller-selected style.
         testCase.Figure.WindowStyle = 'modal';
         testCase.verifyError(@() figontop(testCase.Figure, true), ...
            'figontop:FigWrongWindowStyle')
         testCase.verifyEqual(testCase.Figure.WindowStyle, 'modal')
      end
   end
end
