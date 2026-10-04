classdef testDiscreteColorbar < matlab.unittest.TestCase
   %TESTDISCRETECOLORBAR Verify discrete labels, indices and axes isolation.
   %
   % Run with runtests('libplot/test/testDiscreteColorbar.m'). The expected
   % indices below come from explicit values and interval membership. They
   % do not repeat the helper's mapping implementation.

   properties
      % Each test owns its graphics so another test cannot choose its axes.
      Figure
      Axes
   end

   properties (TestParameter)
      % Zero must remain a quantity, distinct from missing data.
      constant = {0, 5}
      invalidLevels = {[1 1], [1 0], [0 NaN], [0 Inf], [0 1;2 3], ...
         'bad', [0 1i]}
      invalidEdges = {[], 1, [0 0], [1 0], [0 NaN], [0 Inf], ...
         [0 1;2 3], 'bad', [0 1i]}
   end

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         %ADDPROJECTTOPATH Resolve the helper and its existing dependency.

         % Follow the library fixture convention for runs from the repo root.
         import matlab.unittest.fixtures.PathFixture
         testFolder = fileparts(mfilename('fullpath'));
         projectFolder = fileparts(fileparts(testFolder));
         testCase.applyFixture(PathFixture(projectFolder, ...
            'IncludingSubfolders', true));
      end
   end

   methods (TestMethodSetup)
      function createGraphics(testCase)
         %CREATEGRAPHICS Keep hidden figures local to each test.

         % Cleanup runs even after an assertion or expected helper error.
         testCase.Figure = figure('Visible', 'off');
         testCase.addTeardown(@close, testCase.Figure);
         testCase.Axes = axes(testCase.Figure);
         clim(testCase.Axes, [0 10]);
         colormap(testCase.Axes, gray(3));
      end
   end

   methods (Test)
      function testLevelsAndRepeatedValues(testCase)
         %TESTLEVELSANDREPEATEDVALUES Keep small reverse totals distinct.

         % Repeated quantities share a color; missing data do not become zero.
         values = [5 NaN 0 1000 2.5 5 10];
         [bar, cmap, returned] = discrete_colorbar(values, ...
            'Axes', testCase.Axes, 'Levels', [0 2.5 5 10 1000]);
         expected = [3 0 1 5 2 3 4];
         testCase.verifyEqual(returned, expected);
         testCase.verifySize(cmap, [5 3]);
         testCase.verifyEqual(bar.Ticks, 1:5);
         testCase.verifyEqual(bar.TickLabels, {'0';'2.5';'5';'10';'1000'});
         testCase.verifyEqual(testCase.Axes.CLim, [0.5 5.5]);
         testCase.verifyEqual(colormap(testCase.Axes), cmap);
      end

      function testMatrixShapeAndNonfiniteValues(testCase)
         %TESTMATRIXSHAPEANDNONFINITEVALUES Preserve positions and missingness.

         % The unused level remains in the common scale for another panel.
         [~, ~, returned] = discrete_colorbar([10 2.5;NaN 0], ...
            'Axes', testCase.Axes, 'Levels', [0 2.5 5 10]);
         expected = [4 2;0 1];
         testCase.verifyEqual(returned, expected);
         [~, ~, returned] = discrete_colorbar([NaN;Inf;-Inf;0], ...
            'Axes', testCase.Axes, 'Levels', 0);
         expected = [0;0;0;1];
         testCase.verifyEqual(returned, expected);
      end

      function testNearbyLevelLabels(testCase)
         %TESTNEARBYLEVELLABELS Keep distinct levels distinct in their labels.

         % Short decimal formatting would label both of these values as one.
         [bar, ~, returned] = discrete_colorbar([1 1+eps(1)], ...
            'Axes', testCase.Axes, 'Levels', [1 1+eps(1)]);
         expected = [1 2];
         testCase.verifyEqual(returned, expected);
         testCase.verifyEqual(bar.TickLabels, {'1';'1.0000000000000002'});

         % Ordinary decimal quantities must not show long decimal expansions
         % from their binary floating-point representation.
         [bar, ~, returned] = discrete_colorbar([1.3 2.6], ...
            'Axes', testCase.Axes, 'Levels', [1.3 2.6]);
         testCase.verifyEqual(returned, expected);
         testCase.verifyEqual(bar.TickLabels, {'1.3';'2.6'});
      end

      function testBinEdgesAndFinalEndpoint(testCase)
         %TESTBINEDGESANDFINALENDPOINT Assign internal edges to their right bin.

         % Hand-selected endpoints distinguish both sides of each interval.
         values = [0 1 2 4 10 NaN];
         [bar, cmap, returned] = discrete_colorbar(values, ...
            'Axes', testCase.Axes, 'BinEdges', [0 1 4 10]);
         expected = [1 2 2 3 3 0];
         testCase.verifyEqual(returned, expected);
         testCase.verifySize(cmap, [3 3]);
         testCase.verifyEqual(bar.Ticks, 1:3);
         testCase.verifyEqual(bar.TickLabels, ...
            {'[0, 1)';'[1, 4)';'[4, 10]'});
         testCase.verifyEqual(testCase.Axes.CLim, [0.5 3.5]);

         % Adjacent representable values protect the edge inclusion rule.
         [~, ~, returned] = discrete_colorbar( ...
            [1-eps(1) 1 1+eps(1) 4-eps(4) 4], ...
            'Axes', testCase.Axes, 'BinEdges', [0 1 4 10]);
         expected = [1 2 2 2 3];
         testCase.verifyEqual(returned, expected);

         % Preserve short interval labels at ordinary decimal edges.
         [bar, ~, returned] = discrete_colorbar([0 1.3 2.6], ...
            'Axes', testCase.Axes, 'BinEdges', [0 1.3 2.6]);
         expected = [1 2 2];
         testCase.verifyEqual(returned, expected);
         testCase.verifyEqual(bar.TickLabels, {'[0, 1.3)';'[1.3, 2.6]'});
      end

      function testConstantLevels(testCase, constant)
         %TESTCONSTANTLEVELS Label a single quantity without inventing a range.

         % Zero and five use the same one-level rule.
         [bar, cmap, returned] = discrete_colorbar( ...
            [constant constant constant], 'Axes', testCase.Axes, ...
            'Levels', constant);
         expected = [1 1 1];
         testCase.verifyEqual(returned, expected);
         testCase.verifySize(cmap, [1 3]);
         testCase.verifyEqual(bar.Ticks, 1);
         testCase.verifyEqual(str2double(bar.TickLabels), constant);
      end

      function testAllMissingLevels(testCase)
         %TESTALLMISSINGLEVELS Do not label missing values as numeric zero.

         % Empty levels represent the absence of finite quantities.
         [bar, cmap, returned] = discrete_colorbar([NaN Inf;-Inf NaN], ...
            'Axes', testCase.Axes, 'Levels', []);
         expected = [0 0;0 0];
         testCase.verifyEqual(returned, expected);
         testCase.verifyEqual(cmap, [0.88 0.88 0.88]);
         testCase.verifyEmpty(bar.Ticks);
         testCase.verifyEmpty(bar.TickLabels);
      end

      function testExplicitAxesIsolation(testCase)
         %TESTEXPLICITAXESISOLATION Keep a different current axes unchanged.

         % Separate units require each axes to retain its own map and limits.
         other = axes(testCase.Figure, 'Position', [0.6 0.1 0.3 0.8]);
         expectedMap = hot(5);
         colormap(other, expectedMap);
         clim(other, [12 24]);
         axes(other);
         [bar, ~, returned] = discrete_colorbar([0 5], ...
            'Axes', testCase.Axes, 'Levels', [0 5]);
         expected = [1 2];
         testCase.verifyEqual(returned, expected);
         testCase.verifyEqual(bar.Axes, testCase.Axes);
         testCase.verifyEqual(colormap(other), expectedMap);
         testCase.verifyEqual(other.CLim, [12 24]);
      end

      function testLegacyAxesIsolation(testCase)
         %TESTLEGACYAXESISOLATION Restrict the old form to the current axes.

         % This reproduces the baseline leak into a second axes' colormap.
         expectedMap = colormap(testCase.Axes);
         other = axes(testCase.Figure, 'Position', [0.6 0.1 0.3 0.8]);
         clim(other, [0 20]);
         axes(other);
         [bar, returned] = discrete_colorbar([0 10], 'nvals', 4);
         testCase.verifySize(returned, [4 3]);
         testCase.verifyEqual(bar.Axes, other);
         testCase.verifyEqual(colormap(testCase.Axes), expectedMap);
         testCase.verifyEqual(other.CLim, [0 20]);
      end

      function testLegacyFormsAndTicks(testCase)
         %TESTLEGACYFORMSANDTICKS Preserve the measured two-output calls.

         % The legacy no-data form returns ten colors, including with nvals.
         axes(testCase.Axes);
         [~, returned] = discrete_colorbar;
         testCase.verifySize(returned, [10 3]);
         [~, returned] = discrete_colorbar('nvals', 4);
         testCase.verifySize(returned, [10 3]);

         % These rounded labels were observed for both row and column data.
         [bar, returned] = discrete_colorbar([0;10], ...
            'nvals', 4, 'setticks', true, 'location', 'southoutside');
         testCase.verifySize(returned, [4 3]);
         testCase.verifyEqual(bar.Ticks, [1 4 6 9]);
         testCase.verifyEqual(bar.TickLabels, {'1';'4';'6';'9'});
         testCase.verifyEqual(bar.Location, 'southoutside');
         testCase.verifyEqual(testCase.Axes.CLim, [0 10]);
      end

      function testLegacyConstants(testCase, constant)
         %TESTLEGACYCONSTANTS Reproduce the constant-five and zero failures.

         % One tick avoids duplicate ticks and logarithmic precision at zero.
         [bar, returned] = discrete_colorbar([constant constant], ...
            'Axes', testCase.Axes, 'nvals', 4, 'setticks', true);
         testCase.verifySize(returned, [4 3]);
         testCase.verifyEqual(bar.Ticks, constant);
         testCase.verifyEqual(str2double(bar.TickLabels), constant);
      end

      function testInvalidLevels(testCase, invalidLevels)
         %TESTINVALIDLEVELS Reject ambiguous or nonfinite color definitions.

         % An invalid definition must not change graphics before it fails.
         expected = colormap(testCase.Axes);
         testCase.verifyError(@() discrete_colorbar(0, ...
            'Axes', testCase.Axes, 'Levels', invalidLevels), ...
            'discrete_colorbar:invalidLevels');
         testCase.verifyEqual(colormap(testCase.Axes), expected);
      end

      function testInvalidEdges(testCase, invalidEdges)
         %TESTINVALIDEDGES Reject empty, overlapping or nonfinite bins.

         % Strictly increasing edges give each finite value at most one bin.
         testCase.verifyError(@() discrete_colorbar(0, ...
            'Axes', testCase.Axes, 'BinEdges', invalidEdges), ...
            'discrete_colorbar:invalidEdges');
      end

      function testConflictsAndOutsideValues(testCase)
         %TESTCONFLICTSANDOUTSIDEVALUES Do not clamp quantities into false bins.

         % Each failure protects a different way to mislabel a finite value.
         ax = testCase.Axes;
         testCase.verifyError(@() discrete_colorbar(0, 'Axes', ax, ...
            'Levels', [], 'BinEdges', [0 1]), ...
            'discrete_colorbar:definitionConflict');
         testCase.verifyError(@() discrete_colorbar(0, ...
            'Axes', ax, 'Levels', []), 'discrete_colorbar:outsideDefinition');
         testCase.verifyError(@() discrete_colorbar(0.5, ...
            'Axes', ax, 'Levels', [0 1]), 'discrete_colorbar:outsideDefinition');
         testCase.verifyError(@() discrete_colorbar(-0.1, ...
            'Axes', ax, 'BinEdges', [0 1]), 'discrete_colorbar:outsideDefinition');
         testCase.verifyError(@() discrete_colorbar(1.1, ...
            'Axes', ax, 'BinEdges', [0 1]), 'discrete_colorbar:outsideDefinition');
         testCase.verifyError(@() discrete_colorbar(1i, ...
            'Axes', ax, 'Levels', 0), 'discrete_colorbar:invalidData');
         testCase.verifyError(@() discrete_colorbar(0, ...
            'Axes', testCase.Figure, 'Levels', 0), 'discrete_colorbar:invalidAxes');
      end
   end
end
