classdef testPathadd < matlab.unittest.TestCase
   %TESTPATHADD Keep ordinary dotted folders and exclude special descendants.
   %
   % TemporaryFolderFixture uses the runner's isolated TMPDIR. These tests
   % change only the test process path and restore it after every case.

   properties
      root string
   end

   properties (TestParameter)
      % Input separators must not change which descendants enter the path.
      rootSuffix = {"", string(filesep), string(filesep) + filesep}
   end

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve the candidate helper and its existing support functions.
         import matlab.unittest.fixtures.PathFixture
         repo = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(PathFixture(repo, ...
            'IncludingSubfolders', true));
      end
   end

   methods (TestMethodSetup)
      function createIsolatedTree(testCase)
         % Restore the path even if fixture creation or a test assertion fails.
         saved = path;
         testCase.addTeardown(@() path(saved));
         fixture = testCase.applyFixture( ...
            matlab.unittest.fixtures.TemporaryFolderFixture);
         folder = java.io.File(fixture.Folder);
         testCase.root = fullfile(string(folder.getCanonicalPath()), ...
            '.hidden-parent', 'dotted.parent', 'requested.root');
         mkdir(testCase.root)
      end
   end

   methods (Test)
      function testDottedRootKeepsOnlyOrdinaryDescendants(testCase, rootSuffix)
         % Literal directory groups distinguish interior dots from hidden names.
         included = [testCase.root; ...
            fullfile(testCase.root, 'ordinary.child'); ...
            fullfile(testCase.root, 'ordinary.child', 'deeper'); ...
            fullfile(testCase.root, 'CVS-backup'); ...
            fullfile(testCase.root, 'resources-copy')];
         excluded = [fullfile(testCase.root, '.hidden'); ...
            fullfile(testCase.root, '.hidden', 'nested'); ...
            fullfile(testCase.root, '.git'); ...
            fullfile(testCase.root, '.git', 'objects'); ...
            fullfile(testCase.root, '.svn'); ...
            fullfile(testCase.root, 'CVS'); ...
            fullfile(testCase.root, 'CVS', 'nested'); ...
            fullfile(testCase.root, 'private'); ...
            fullfile(testCase.root, 'private', 'nested'); ...
            fullfile(testCase.root, '+sample'); ...
            fullfile(testCase.root, '+sample', 'nested'); ...
            fullfile(testCase.root, '@SampleClass'); ...
            fullfile(testCase.root, '@SampleClass', 'nested'); ...
            fullfile(testCase.root, 'resources'); ...
            fullfile(testCase.root, 'resources', 'nested')];
         for folder = [included(2:end); excluded].'
            mkdir(folder)
         end
         probe = fullfile(testCase.root, 'ordinary.child', ...
            'pathaddDottedFixture.m');
         writelines("% Path lookup fixture.", probe);

         % Check the native path and resolution rather than reconstructing filters.
         expected = path;
         oldpath = pathadd(testCase.root + rootSuffix);
         testCase.verifyEqual(oldpath, expected)
         entries = string(strsplit(path, pathsep));
         selected = entries == testCase.root ...
            | startsWith(entries, testCase.root + filesep);
         returned = sort(entries(selected).');
         expected = sort(included);
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(string(which('pathaddDottedFixture')), probe)

         % The returned path is sufficient to undo the change exactly.
         path(oldpath)
         testCase.verifyEqual(path, oldpath)
      end

      function testCustomPatternsRemainLiteralSubstrings(testCase)
         % Custom patterns may match only part of a folder name.
         included = [testCase.root; ...
            fullfile(testCase.root, 'my-customXignore-folder')];
         excluded = [fullfile(testCase.root, 'my-custom.ignore-folder'); ...
            fullfile(testCase.root, 'my-custom.ignore-folder', 'nested'); ...
            fullfile(testCase.root, 'SkipZone'); ...
            fullfile(testCase.root, 'SkipZone', 'nested')];
         for folder = [included(2:end); excluded].'
            mkdir(folder)
         end
         expected = path;
         oldpath = pathadd(testCase.root, true, '-begin', ...
            ["custom.ignore"; "Skip"]);
         testCase.verifyEqual(oldpath, expected)
         entries = string(strsplit(path, pathsep));
         selected = entries == testCase.root ...
            | startsWith(entries, testCase.root + filesep);
         returned = sort(entries(selected).');
         expected = sort(included);
         testCase.verifyEqual(returned, expected)
         path(oldpath)
         testCase.verifyEqual(path, oldpath)

         % Explicit custom patterns still match ancestors of the requested root.
         returned = pathadd(testCase.root, true, '-end', '.hidden-parent');
         testCase.verifyEqual(returned, oldpath)
         testCase.verifyEqual(path, oldpath)
      end
   end
end
