classdef testAbline < matlab.unittest.TestCase
   %TESTABLINE Verify coefficients, marker colors and plot-state recovery.

   properties (TestParameter)
      % These cases retain the meaningful legacy marker-color examples.
      marker = {'scatter', 'face', 'edge'}
   end

   properties
      Figure
      Axes
   end

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve the public plotting helper from this test's repository.
         import matlab.unittest.fixtures.PathFixture
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(PathFixture(root, IncludingSubfolders=true));
      end
   end

   methods (TestMethodSetup)
      function createFigure(testCase)
         % Each case owns its axes and leaves other figures untouched.
         testCase.Figure = figure('Visible', 'off');
         testCase.addTeardown(@delete, testCase.Figure);
         testCase.Axes = axes(testCase.Figure, 'XLim', [0, 2]);
      end
   end

   methods (Test)
      function scalarSlope(testCase)
         % One coefficient means slope 2 and zero intercept.
         returned = abline(testCase.Axes, 2);
         expected = [0, 4];
         testCase.verifyEqual(returned.YData, expected)
      end

      function coefficientVector(testCase)
         % A slope/intercept vector gives y=2*x+3 at fixed endpoints.
         returned = abline(testCase.Axes, [2, 3]);
         expected = [3, 7];
         testCase.verifyEqual(returned.YData, expected)
      end

      function explicitCoefficientsAndOptions(testCase)
         % Native line options must survive coefficient parsing.
         returned = abline(testCase.Axes, 2, 3, ...
            'Color', [0.1, 0.2, 0.3], 'LineStyle', ':');
         expected = [3, 7];
         testCase.verifyEqual(returned.YData, expected)
         testCase.verifyEqual(returned.Color, [0.1, 0.2, 0.3])
         testCase.verifyEqual(returned.LineStyle, ':')
      end

      function fittedMarkerColor(testCase, marker)
         % Exact collinear points have slope 2, intercept 3 and known RGB.
         color = [0.2, 0.4, 0.6];
         if strcmp(marker, 'scatter')
            scatter(testCase.Axes, [0, 1, 2], [3, 5, 7], 36, color, 'filled');
         elseif strcmp(marker, 'face')
            plot(testCase.Axes, [0, 1, 2], [3, 5, 7], 'o', ...
               'MarkerFaceColor', color);
         else
            plot(testCase.Axes, [0, 1, 2], [3, 5, 7], 'o', ...
               'MarkerEdgeColor', color);
         end
         testCase.Axes.XLim = [0, 2];
         returned = abline(testCase.Axes);
         expected = [3, 7];
         testCase.verifyEqual(returned.YData, expected, 'AbsTol', 1e-12)
         testCase.verifyEqual(returned.Color, color)
      end

      function restoresPlotStateAfterInvalidOption(testCase)
         % Failed native option validation must restore the figure's mode.
         testCase.Figure.NextPlot = 'new';
         expected = testCase.Figure.NextPlot;
         returned = false;
         try
            abline(testCase.Axes, 2, 3, 'NotALineProperty', true);
         catch
            returned = true;
         end
         testCase.verifyTrue(returned)
         testCase.verifyEqual(testCase.Figure.NextPlot, expected)
      end
   end
end
