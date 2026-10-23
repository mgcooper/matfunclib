classdef testDefaultcolors < matlab.unittest.TestCase
   %TESTDEFAULTCOLORS Verify palette counts and the optional provider boundary.
   %
   % Run with runtests('libplot/test/testDefaultcolors.m'). Literal colors and
   % explicit repeated blocks protect order without repeating modulo indexing.

   properties
      % Each case owns its files, path and graphics settings.
      LibraryFolder
      ScratchFolder
   end

   properties (Constant, Access = private)
      % These are the fourteen historical rows, independent of root theme.
      Extension = [0.25 0.80 0.54; 0.76 0 0.47; 0.83 0.14 0.14; ...
         1 0.54 0; 0.47 0.25 0.80; 0 0 1; 1 0 0; 0 1 0; ...
         0 0 0.172413793103448; 1 0.103448275862069 0.724137931034483; ...
         1 0.827586206896552 0; 0 0.344827586206897 0; ...
         0.517241379310345 0.517241379310345 1; ...
         0.620689655172414 0.310344827586207 0.275862068965517]
      CountError = 'matfunclib:defaultcolors:invalidCount'
      MissingError = 'matfunclib:defaultcolors:missingProvider'
   end

   properties (TestParameter)
      % Non-seven-row roots expose a hard-coded twenty-one-row cycle.
      rootOrder = struct( ...
         'sevenA', [0.1 0.2 0.3; 0.2 0.3 0.4; 0.3 0.4 0.5; ...
         0.4 0.5 0.6; 0.5 0.6 0.7; 0.6 0.7 0.8; 0.7 0.8 0.9], ...
         'sevenB', [0.9 0.1 0.2; 0.8 0.2 0.3; 0.7 0.3 0.4; ...
         0.6 0.4 0.5; 0.5 0.5 0.6; 0.4 0.6 0.7; 0.3 0.7 0.8], ...
         'three', [0.2 0.4 0.6; 0.3 0.5 0.7; 0.4 0.6 0.8])
      count = {0, 1, 7, 21, 22, 42, 43}
      invalidCount = {-1, 1.5, NaN, Inf, -Inf, [1 2], ones(2), ...
         '3', "3", {3}, true, 1+1i}
      numericCount = {single(22), uint8(22), uint64(22)}
   end

   methods (TestMethodSetup)
      function isolateCase(testCase)
         %ISOLATECASE Keep providers and user paths out of ordinary cases.

         % Register restoration before changing files, paths or root settings.
         originalPath = path;
         testCase.addTeardown(@path, originalPath);
         import matlab.unittest.fixtures.TemporaryFolderFixture
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         testCase.ScratchFolder = fixture.Folder;
         originalFolder = pwd;
         testCase.addTeardown(@cd, originalFolder);
         testFolder = fileparts(mfilename('fullpath'));
         testCase.LibraryFolder = fileparts(testFolder);
         entries = string(strsplit(path, pathsep));
         entries = entries(startsWith(entries, string(matlabroot) + filesep));
         path(char(strjoin(entries, pathsep)));
         addpath(testFolder, testCase.LibraryFolder);
         cd(testCase.ScratchFolder);
         testCase.clearProviders;
         testCase.addTeardown(@testDefaultcolors.clearProviders);

         % Preserve other tests' figures and the user's root defaults.
         originalFigures = findall(groot, 'Type', 'figure');
         testCase.addTeardown(@testDefaultcolors.closeNewFigures, ...
            originalFigures);
         originalOrder = get(groot, 'defaultaxescolororder');
         originalVisibility = get(groot, 'defaultfigurevisible');
         testCase.addTeardown(@set, groot, ...
            'defaultaxescolororder', originalOrder, ...
            'defaultfigurevisible', originalVisibility);
         set(groot, 'defaultfigurevisible', 'off');
      end
   end

   methods (Test)
      function testCountsAndOrder(testCase, rootOrder, count)
         %TESTCOUNTSANDORDER Preserve prefixes and whole assembled cycles.

         % Three explicitly concatenated blocks cover every requested count.
         set(groot, 'defaultaxescolororder', rootOrder);
         assembled = [rootOrder; testCase.Extension];
         threeBlocks = [assembled; assembled; assembled];
         expected = threeBlocks(1:count, :);
         returned = defaultcolors(count);
         testCase.verifyEqual(returned, expected);
      end

      function testEmptyAndNoArgument(testCase, rootOrder)
         %TESTEMPTYANDNOARGUMENT Distinguish full order from default count.

         % A short root makes the no-argument request cross a wrap boundary.
         set(groot, 'defaultaxescolororder', rootOrder);
         assembled = [rootOrder; testCase.Extension];
         expected = assembled;
         returned = defaultcolors([]);
         testCase.verifyEqual(returned, expected);
         twoBlocks = [assembled; assembled];
         expected = twoBlocks(1:21, :);
         returned = defaultcolors;
         testCase.verifyEqual(returned, expected);
      end

      function testNumericCountClasses(testCase, numericCount)
         %TESTNUMERICCOUNTCLASSES Accept real integer counts across types.

         % Numeric representation must not change the requested palette rows.
         fixedOrder = [0.1 0.2 0.3; 0.2 0.3 0.4; 0.3 0.4 0.5; ...
            0.4 0.5 0.6; 0.5 0.6 0.7; 0.6 0.7 0.8; 0.7 0.8 0.9];
         set(groot, 'defaultaxescolororder', fixedOrder);
         expected = [fixedOrder; testCase.Extension; fixedOrder(1, :)];
         returned = defaultcolors(numericCount);
         testCase.verifyEqual(returned, expected);
      end

      function testInvalidCounts(testCase, invalidCount)
         %TESTINVALIDCOUNTS Reject invalid values before provider resolution.

         % Both branches must report the count contract, even without providers.
         expected = testCase.CountError;
         testCase.verifyError(@() defaultcolors(invalidCount), expected);
         testCase.verifyError(@() defaultcolors(invalidCount, ...
            palette="distinguishable"), expected);
      end

      function testOptionalEmptyAndZero(testCase)
         %TESTOPTIONALEMPTYANDZERO Require a count but no provider for zero.

         % Empty means full assembly only for the ordinary palette.
         testCase.verifyEmpty(which('makedistinguishablecolors'));
         expected = testCase.CountError;
         testCase.verifyError(@() defaultcolors([], ...
            palette="distinguishable"), expected);
         expected = zeros(0, 3);
         returned = defaultcolors(0, palette="distinguishable");
         testCase.verifyEqual(returned, expected);
      end

      function testOrdinaryWithoutOptionalSources(testCase)
         %TESTORDINARYWITHOUTOPTIONALSOURCES Run a copied ordinary entry alone.

         % The copied file cannot discover optional sources through its folder.
         testCase.removeImageToolbox;
         copyfile(fullfile(testCase.LibraryFolder, 'defaultcolors.m'), ...
            testCase.ScratchFolder);
         rmpath(testCase.LibraryFolder);
         testCase.clearProviders;
         testCase.verifyEmpty(which('makedistinguishablecolors'));
         testCase.verifyEmpty(which('distinguishable_colors'));
         testCase.verifyEmpty(which('colorspace'));
         fixedOrder = [0.1 0.2 0.3; 0.2 0.3 0.4; 0.3 0.4 0.5; ...
            0.4 0.5 0.6; 0.5 0.6 0.7; 0.6 0.7 0.8; 0.7 0.8 0.9];
         set(groot, 'defaultaxescolororder', fixedOrder);
         originalPath = path;
         returned = defaultcolors(10000);
         expected = [10000 3];
         testCase.verifySize(returned, expected);
         expected = [fixedOrder(1, :); testCase.Extension(end, :); ...
            fixedOrder(1, :); fixedOrder(1, :); fixedOrder(4, :)];
         testCase.verifyEqual(returned([1 21 22 9997 10000], :), expected);
         expected = originalPath;
         testCase.verifyEqual(path, expected);
      end

      function testMissingOptionalEntry(testCase)
         %TESTMISSINGOPTIONALENTRY Name the missing dynamically loaded helper.

         % A positive explicit request must not return the ordinary palette.
         returned = testCase.captureError(@() defaultcolors(3, ...
            palette="distinguishable"));
         expected = testCase.MissingError;
         testCase.verifyEqual(returned.identifier, expected);
         testCase.verifySubstring(returned.message, ...
            'makedistinguishablecolors');
      end

      function testMissingAlgorithm(testCase)
         %TESTMISSINGALGORITHM Name an absent real color-selection provider.

         % Copy only the dispatcher to make this a physical provider absence.
         testCase.copyOptionalFiles("makedistinguishablecolors.m");
         returned = testCase.captureError(@() defaultcolors(3, ...
            palette="distinguishable"));
         expected = testCase.MissingError;
         testCase.verifyEqual(returned.identifier, expected);
         testCase.verifySubstring(returned.message, 'distinguishable_colors');
      end

      function testMissingFallback(testCase)
         %TESTMISSINGFALLBACK Name colorspace when neither converter is present.

         % Retain the actual algorithm while excluding both conversion routes.
         testCase.removeImageToolbox;
         testCase.copyOptionalFiles(["makedistinguishablecolors.m", ...
            "distinguishable_colors.m"]);
         testCase.verifyEmpty(which('colorspace'));
         returned = testCase.captureError(@() defaultcolors(3, ...
            palette="distinguishable"));
         expected = testCase.MissingError;
         testCase.verifyEqual(returned.identifier, expected);
         testCase.verifySubstring(returned.message, 'colorspace');
      end

      function testRealOptionalProvider(testCase)
         %TESTREALOPTIONALPROVIDER Preserve the white-background conversion.

         % The unchanged provider supplies an independent integration oracle.
         testCase.addRealProviders;
         expected = testCase.realProviderColors(12);
         originalPath = path;
         returned = defaultcolors(12, palette="distinguishable");
         testCase.verifyEqual(returned, expected);
         testCase.verifyTrue(all(isfinite(returned), 'all'));
         testCase.verifyGreaterThanOrEqual(returned, 0);
         testCase.verifyLessThanOrEqual(returned, 1);
         expected = originalPath;
         testCase.verifyEqual(path, expected);
      end

      function testColorspaceWithoutImageToolbox(testCase)
         %TESTCOLORSPACEWITHOUTIMAGETOOLBOX Exercise the real colorspace route.

         % Removing this process's IPT paths leaves the installation intact.
         testCase.removeImageToolbox;
         testCase.addRealProviders;
         conversion = @(x) colorspace('RGB->Lab', x);
         expected = distinguishable_colors(12, 'w', conversion);
         returned = defaultcolors(12, palette="distinguishable");
         testCase.verifyEqual(returned, expected);
         testCase.verifyTrue(all(isfinite(returned), 'all'));
      end

      function testProviderFailurePropagates(testCase)
         %TESTPROVIDERFAILUREPROPAGATES Preserve a genuine algorithm failure.

         % The provider rejects more than 9000 colors before conversion.
         testCase.addRealProviders;
         expected = testCase.captureError( ...
            @() distinguishable_colors(9001, 'w'));
         returned = testCase.captureError(@() defaultcolors(9001, ...
            palette="distinguishable"));
         testCase.verifyEqual(returned.identifier, expected.identifier);
         testCase.verifyEqual(returned.message, expected.message);
      end

      function testOrdinaryDependencyClosures(testCase)
         %TESTORDINARYDEPENDENCYCLOSURES Measure both analyzers with providers.

         % Use the canonical analyzer and its tracked support libraries.
         projectFolder = fileparts(testCase.LibraryFolder);
         libraries = ["functools", "libsys", "liblogic", "libtext", ...
            "libcells", "libarrays", "libstruct", "libdata"];
         for library = libraries
            addpath(genpath(fullfile(projectFolder, library)));
         end
         expected = fullfile(projectFolder, 'functools', 'getRequiredFiles.m');
         testCase.verifyEqual(which('getRequiredFiles'), expected);
         testCase.addRealProviders;
         consumer = fullfile(testCase.ScratchFolder, 'paletteConsumer.m');
         testCase.writeFile(consumer, sprintf([ ...
            'function colors = paletteConsumer\n' ...
            '%%PALETTECONSUMER Request only ordinary colors.\n' ...
            'colors = defaultcolors(7);\nend\n']));
         referenceFolder = fullfile(testCase.ScratchFolder, 'reference');
         mkdir(referenceFolder);

         % Exact project-file closure catches optional code even without IPT.
         [files, products] = ...
            matlab.codetools.requiredFilesAndProducts(consumer);
         requirements = getRequiredFiles(string(consumer), ...
            referenceList=string(referenceFolder));
         expected = sort(string({consumer; ...
            fullfile(testCase.LibraryFolder, 'defaultcolors.m')}));
         testCase.verifyEqual(sort(string(files(:))), expected);
         testCase.verifyEqual(sort(requirements.requiredFiles(:)), expected);
         expected = "MATLAB";
         testCase.verifyEqual(string({products.Name}), expected);
         testCase.verifyEqual(string({requirements.requiredProducts.Name}), ...
            expected);
      end

      function testPlotdefaultcolorsIntegration(testCase)
         %TESTPLOTDEFAULTCOLORSINTEGRATION Keep all three real palette plots.

         % Literal ordinary colors and the real provider cover both call modes.
         testCase.addRealProviders;
         fixedOrder = [0.1 0.2 0.3; 0.2 0.3 0.4; 0.3 0.4 0.5; ...
            0.4 0.5 0.6; 0.5 0.6 0.7; 0.6 0.7 0.8; 0.7 0.8 0.9];
         set(groot, 'defaultaxescolororder', fixedOrder);
         ordinary = [fixedOrder; testCase.Extension(1:5, :)];
         distinct = testCase.realProviderColors(12);
         before = findall(groot, 'Type', 'figure');
         originalPath = path;
         plotdefaultcolors;
         figures = setdiff(findall(groot, 'Type', 'figure'), before);
         expected = 3;
         testCase.assertNumElements(figures, expected);
         for index = 1:numel(figures)
            axesHandle = findobj(figures(index), 'Type', 'axes');
            switch axesHandle.Title.String
               case 'distinguishable colors'
                  expected = distinct(1:8, :);
               case 'default colors'
                  expected = ordinary(1:8, :);
               case 'default colors - extended'
                  expected = ordinary;
               otherwise
                  testCase.assertFail('Unexpected palette plot title.');
            end
            lines = findobj(axesHandle, 'Type', 'line');
            heights = arrayfun(@(line) line.YData(end), lines);
            [~, order] = sort(heights, 'descend');
            returned = vertcat(lines(order).Color);
            testCase.verifyEqual(returned, expected);
         end
         expected = fixedOrder;
         testCase.verifyEqual(get(groot, 'defaultaxescolororder'), expected);
         expected = originalPath;
         testCase.verifyEqual(path, expected);
      end
   end

   methods (Access = private)
      function addRealProviders(testCase)
         %ADDREALPROVIDERS Resolve the unchanged sources beside the new helper.

         % This explicit path addition belongs only to the test fixture.
         addpath(fullfile(testCase.LibraryFolder, 'distinguishable_colors'));
         testCase.clearProviders;
      end

      function copyOptionalFiles(testCase, names)
         %COPYOPTIONALFILES Build an actual incomplete optional installation.

         % Omitted providers are physically absent from this isolated path.
         for name = names
            copyfile(fullfile(testCase.LibraryFolder, ...
               'distinguishable_colors', name), testCase.ScratchFolder);
         end
         testCase.clearProviders;
      end

      function removeImageToolbox(testCase)
         %REMOVEIMAGETOOLBOX Make real colorspace fallback reproducible.

         % Filter only this process's path; never alter installed product files.
         entries = string(strsplit(path, pathsep));
         imageRoot = string(fullfile(matlabroot, 'toolbox', 'images'));
         entries = entries(~(entries == imageRoot | ...
            startsWith(entries, imageRoot + filesep)));
         path(char(strjoin(entries, pathsep)));
         testCase.clearProviders;
         testCase.assertEmpty(which('makecform'));
         testCase.assertEmpty(which('applycform'));
      end
   end

   methods (Static, Access = private)
      function colors = realProviderColors(count)
         %REALPROVIDERCOLORS Use the original documented conversion interface.

         % The integration oracle is the unchanged provider, not its dispatcher.
         if ~isempty(which('makecform')) && ~isempty(which('applycform'))
            colors = distinguishable_colors(count, 'w');
         else
            conversion = @(x) colorspace('RGB->Lab', x);
            colors = distinguishable_colors(count, 'w', conversion);
         end
      end

      function exception = captureError(callable)
         %CAPTUREERROR Return an actual failure for identifier/message checks.

         % Absence of the expected failure must fail the test itself.
         try
            callable();
         catch exception
            return
         end
         error('matfunclib:testDefaultcolors:missingError', ...
            'The call unexpectedly succeeded.');
      end

      function writeFile(filename, content)
         %WRITEFILE Close each fixture file before native dependency analysis.

         % The owning TemporaryFolderFixture handles removal after failures.
         fid = fopen(filename, 'w');
         assert(fid >= 0);
         cleanup = onCleanup(@() fclose(fid));
         fprintf(fid, '%s', content);
      end

      function clearProviders
         %CLEARPROVIDERS Prevent cached functions from masking path absence.

         % Only functions used by this suite are cleared from this process.
         clear defaultcolors makedistinguishablecolors distinguishable_colors
         clear colorspace makecform applycform
      end

      function closeNewFigures(originalFigures)
         %CLOSENEWFIGURES Preserve figures that existed before this test case.

         % Never close graphics owned by another test or an interactive caller.
         created = setdiff(findall(groot, 'Type', 'figure'), originalFigures);
         close(created);
      end
   end
end
