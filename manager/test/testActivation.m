classdef testActivation < matlab.unittest.TestCase
   %TESTACTIVATION Checkout precedence and explicit activation options.

   properties
      repoRoot char
      root char
      checkout char
      addon char
      toolbox char
      savedPath char
      savedFolder char
      savedEnv cell
   end

   properties (Constant)
      envNames = {'MATLAB_DIRECTORY_PATH', 'MATLAB_TOOLBOX_PATH'}
   end

   properties (TestParameter)
      initialPaths = {'absent', 'later'}
   end

   methods (TestClassSetup)
      function addLibrary(testCase)
         % Resolve the real public entry and its tracked dependencies.
         import matlab.unittest.fixtures.PathFixture
         repo = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.repoRoot = repo;
         testCase.applyFixture(PathFixture(repo, ...
            'IncludingSubfolders', true));
      end
   end

   methods (TestMethodSetup)
      function makeWorld(testCase)
         % Restore caller state before the fixture removes a goto target.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         testCase.savedPath = path;
         testCase.savedFolder = pwd;
         testCase.savedEnv = cellfun(@getenv, testCase.envNames, ...
            'UniformOutput', false);
         tmp = testCase.applyFixture(TemporaryFolderFixture);
         testCase.addTeardown(@() testCase.restoreState());
         testCase.root = tmp.Folder;
         testCase.checkout = fullfile(tmp.Folder, 'checkout');
         testCase.addon = fullfile(tmp.Folder, 'addon');
         testCase.toolbox = fullfile(tmp.Folder, 'toolboxes', 'tbfixture');
         mkdir(testCase.checkout)
         mkdir(testCase.addon)
         mkdir(testCase.toolbox)
         setenv('MATLAB_DIRECTORY_PATH', tmp.Folder)
         setenv('MATLAB_TOOLBOX_PATH', fullfile(tmp.Folder, 'toolboxes'))

         % Literal results distinguish callable code without reproducing lookup.
         testCase.writeMarker(testCase.addon, 'marker', 29);
         testCase.writeMarker(fullfile(testCase.checkout, 'toolbox'), ...
            'marker', 17);
         testCase.writeMarker(testCase.toolbox, 'marker', 17);
         testCase.writeMarker(fullfile(testCase.checkout, 'excluded'), ...
            'excluded', 41);
         testCase.writeMarker(fullfile(testCase.toolbox, 'excluded'), ...
            'excluded', 41);
         projectlist = table({'fixture'}, {testCase.checkout}, {{}}, ...
            false, {testCase.checkout}, VariableNames={'name', 'folder', ...
            'activefiles', 'activeproject', 'activefolder'});
         writeprjdirectory(projectlist)
         toolboxes = table({'tbfixture'; 'untouched'}, ...
            {testCase.toolbox; testCase.addon}, [false; true], [""; ""], ...
            VariableNames={'name', 'source', 'active', 'library'});
         writetbdirectory(toolboxes)
         addpath(testCase.addon, '-begin')
      end
   end

   methods (Test)
      function testDefaultSelectsCheckout(testCase, initialPaths)
         % Exercise both missing and already shadowed checkout paths.
         if strcmp(initialPaths, 'later')
            addpath(fullfile(testCase.checkout, 'toolbox'), '-end')
         end
         testCase.verifyEqual(c6yfixture.marker(), 29)
         before = fileread(gettbdirectorypath());
         projectBefore = readprjdirectory();
         returned = activate('fixture', asproject=true, silent=true);
         testCase.verifyTrue(returned)
         expected = 17;
         testCase.verifyEqual(c6yfixture.marker(), expected)
         testCase.verifyEqual(which('c6yfixture.marker'), ...
            fullfile(testCase.checkout, 'toolbox', '+c6yfixture', 'marker.m'))
         testCase.verifyEqual(fileread(gettbdirectorypath()), before)
         testCase.verifyEqual(readprjdirectory(), projectBefore)
         testCase.verifyEqual(pwd, testCase.savedFolder)
         testCase.verifyTrue(testCase.onPath(testCase.addon))
      end

      function testExplicitEndKeepsAddonFirst(testCase)
         % An intentional append retains the existing resolution choice.
         activate('fixture', asproject=true, pathloc='-end', silent=true)
         expected = 29;
         testCase.verifyEqual(c6yfixture.marker(), expected)
         testCase.verifyTrue(testCase.onPath( ...
            fullfile(testCase.checkout, 'toolbox')))
      end

      function testExplicitBeginSelectsCheckout(testCase)
         % The public option must reach the actual path operation.
         activate('fixture', asproject=true, pathloc='-begin', silent=true)
         expected = 17;
         testCase.verifyEqual(c6yfixture.marker(), expected)
      end

      function testParserDefaultsDoNotLeak(testCase)
         % A2 retains the owner's explicit request until an explicit update.
         activate('fixture', asproject=true, pathloc='-end', silent=true)
         testCase.verifyEqual(c6yfixture.marker(), 29)
         activate('fixture', asproject=true, silent=true)
         testCase.verifyEqual(c6yfixture.marker(), 29)
         activate('fixture', asproject=true, pathloc='-begin', silent=true)
         testCase.verifyEqual(c6yfixture.marker(), 17)
         activate('fixture', asproject=true, pathloc='-end', silent=true)
         testCase.verifyEqual(c6yfixture.marker(), 29)
      end

      function testChildExclusion(testCase)
         % Exclusions prevent newly adding unwanted callable folders.
         activate('fixture', asproject=true, except={'excluded'}, silent=true)
         testCase.verifyEqual(c6yfixture.marker(), 17)
         testCase.verifyEmpty(which('c6yfixture.excluded'))
         testCase.verifyFalse(testCase.onPath( ...
            fullfile(testCase.checkout, 'excluded')))
      end

      function testRootExclusion(testCase)
         % A second unfiltered add must not bypass the supplied exclusion.
         activate('fixture', asproject=true, except=testCase.checkout, ...
            silent=true)
         testCase.verifyFalse(testCase.onPath(testCase.checkout))
         testCase.verifyEqual(c6yfixture.marker(), 29)
      end

      function testOrdinaryToolboxStillAppends(testCase)
         % Nonexclusive toolbox activation retains its existing default.
         activate('tbfixture', silent=true)
         testCase.verifyEqual(c6yfixture.marker(), 29)
         returned = readtbdirectory();
         testCase.verifyEqual(logical(returned.active), [true; true])
      end

      function testOrdinaryOptionsStillApply(testCase)
         % The same options remain supported by ordinary activation.
         activate('tbfixture', pathloc='-begin', except={'excluded'}, ...
            silent=true)
         testCase.verifyEqual(c6yfixture.marker(), 17)
         testCase.verifyEmpty(which('c6yfixture.excluded'))
      end

      function testGotoUsesCheckout(testCase)
         % Explicit goto changes only the requested working folder.
         activate('fixture', 'goto', asproject=true, silent=true)
         testCase.verifyEqual(pwd, testCase.checkout)
         testCase.verifyEqual(c6yfixture.marker(), 17)
      end

      function testInvalidPositionLeavesState(testCase)
         % Invalid options must fail before adding paths or changing folders.
         expected = path;
         caught = false;
         try
            activate('fixture', 'goto', asproject=true, pathloc='invalid', ...
               silent=true)
         catch
            caught = true;
         end
         testCase.verifyTrue(caught)
         testCase.verifyEqual(path, expected)
         testCase.verifyEqual(pwd, testCase.savedFolder)
      end

      function testCheckoutCanSupplyPathHelpers(testCase)
         % Activation must finish when its path helper belongs to the checkout.
         support = fullfile(testCase.checkout, 'support');
         copyfile(fullfile(testCase.repoRoot, 'libsys'), support)
         addpath(support, '-begin')
         rmpath(genpath(fullfile(testCase.repoRoot, 'libsys')))
         expected = fullfile(support, 'pathadd.m');
         testCase.assertEqual(which('pathadd'), expected)
         returned = activate('fixture', asproject=true, silent=true);
         testCase.verifyTrue(returned)
         testCase.verifyEqual(c6yfixture.marker(), 17)
         testCase.verifyEqual(which('pathadd'), expected)
      end
   end

   methods (Access = private)
      function restoreState(testCase)
         % Restore state after successful calls and assertion failures alike.
         cd(testCase.savedFolder)
         path(testCase.savedPath)
         for n = 1:numel(testCase.envNames)
            setenv(testCase.envNames{n}, testCase.savedEnv{n})
         end
      end

      function returned = onPath(~, folder)
         % Compare complete entries so sibling prefixes cannot pass.
         returned = any(strcmp(strsplit(path, pathsep), folder));
      end

      function writeMarker(~, folder, name, value)
         % Build independent package calls within the owned temporary root.
         package = fullfile(folder, '+c6yfixture');
         mkdir(package)
         writelines(["function returned = " + name + "()"; ...
            "% Fixture literal distinguishes two same-name implementations."; ...
            "returned = " + value + ";"; "end"], ...
            fullfile(package, name + ".m"))
      end
   end
end
