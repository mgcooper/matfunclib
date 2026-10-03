classdef testUpdateTbDirectoryOptions < matlab.unittest.TestCase
   %TESTUPDATETBDIRECTORYOPTIONS Check option parsing through real file updates.

   properties
      regDir string
      existingSource string
      recordedSource string
      directoryFile string
      savedEnv cell = {}
   end

   properties (Constant)
      envNames = {'MATLAB_DIRECTORY_PATH', 'MATLAB_PROJECT_PATH', ...
         'MATLAB_TOOLBOX_PATH'}
   end

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         %ADDPROJECTTOPATH Use the tracked manager and converter dependencies.
         import matlab.unittest.fixtures.PathFixture

         % A path fixture restores the caller's path after this suite.
         projectFolder = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(PathFixture(projectFolder, ...
            'IncludingSubfolders', true));
      end
   end

   methods (TestMethodSetup)
      function createToolboxDirectory(testCase)
         %CREATETOOLBOXDIRECTORY Isolate every file update in a temporary folder.
         import matlab.unittest.fixtures.TemporaryFolderFixture

         % Register restoration before any fixture or test writes a file.
         testCase.savedEnv = cellfun(@getenv, testCase.envNames, ...
            'UniformOutput', false);
         testCase.addTeardown(@() testCase.restoreEnvironment());

         % The fixture removes its folder after success or a handled failure.
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         testCase.regDir = string(fixture.Folder);

         % The stale row can resolve to one existing stand-alone toolbox.
         toolboxRoot = fullfile(testCase.regDir, 'toolboxes');
         testCase.existingSource = fullfile(toolboxRoot, 'tbone');
         testCase.recordedSource = fullfile(testCase.regDir, 'old', 'tbone');
         testCase.directoryFile = fullfile(testCase.regDir, ...
            'toolboxdirectory.csv');
         setenv('MATLAB_DIRECTORY_PATH', testCase.regDir);
         setenv('MATLAB_PROJECT_PATH', testCase.regDir);
         setenv('MATLAB_TOOLBOX_PATH', toolboxRoot);
         mkdir(testCase.existingSource);
         initial = table({'tbone'}, {char(testCase.recordedSource)}, ...
            false, "oldlibrary", ...
            'VariableNames', {'name', 'source', 'active', 'library'});
         writetable(initial, testCase.directoryFile);
      end
   end

   methods (Test)
      function testNoOptionsKeepsDefaultDryRun(testCase)
         %TESTNOOPTIONSKEEPSDEFAULTDRYRUN Return corrections without file writes.
         before = fileread(testCase.directoryFile);
         returned = updatetbdirectory('paths');
         testCase.verifyCorrectedRow(returned);
         returned = fileread(testCase.directoryFile);
         expected = before;
         testCase.verifyEqual(returned, expected);
         testCase.verifyEmpty(dir(fullfile(testCase.regDir, 'tbd_*.mat')));
      end

      function testExplicitFalseWritesAndBacksUp(testCase)
         %TESTEXPLICITFALSEWRITESANDBACKSUP Exercise the real writer and backup.
         returned = updatetbdirectory('paths', 'dryrun', false);
         testCase.verifyCorrectedRow(returned);
         testCase.verifyCorrectedRow(readtbdirectory(testCase.directoryFile));

         % The backup must retain the recorded source from before the update.
         backups = dir(fullfile(testCase.regDir, 'tbd_*.mat'));
         testCase.assertNumElements(backups, 1);
         backup = load(fullfile(backups.folder, backups.name), ...
            'toolboxes_backup');
         returned = {backup.toolboxes_backup.source, ...
            string(backup.toolboxes_backup.library)};
         expected = {{char(testCase.recordedSource)}, "oldlibrary"};
         testCase.verifyEqual(returned, expected);
      end

      function testUnknownOptionHasNamedError(testCase)
         %TESTUNKNOWNOPTIONHASNAMEDERROR Reject unknown names before file writes.
         before = fileread(testCase.directoryFile);
         testCase.verifyError( ...
            @() updatetbdirectory('paths', 'unknown', false), ...
            'matfunclib:updatetbdirectory:unknownOption');
         returned = fileread(testCase.directoryFile);
         expected = before;
         testCase.verifyEqual(returned, expected);
         testCase.verifyEmpty(dir(fullfile(testCase.regDir, 'tbd_*.mat')));
      end

      function testTrailingOnlyNameKeepsDefaultDryRun(testCase)
         %TESTTRAILINGONLYNAMEKEEPSDEFAULTDRYRUN Keep defaults after a dropped tail.
         before = fileread(testCase.directoryFile);
         returned = updatetbdirectory('paths', 'dryrun');
         testCase.verifyCorrectedRow(returned);
         returned = fileread(testCase.directoryFile);
         expected = before;
         testCase.verifyEqual(returned, expected);
         testCase.verifyEmpty(dir(fullfile(testCase.regDir, 'tbd_*.mat')));
      end
   end

   methods (Access = private)
      function restoreEnvironment(testCase)
         %RESTOREENVIRONMENT Keep environment changes within each test.
         for k = 1:numel(testCase.envNames)
            % Restore saved values even if setup or the test fails.
            setenv(testCase.envNames{k}, testCase.savedEnv{k});
         end
      end

      function verifyCorrectedRow(testCase, toolboxes)
         %VERIFYCORRECTEDROW Compare results with the fixture's known location.
         returned = {string(toolboxes.name), string(toolboxes.source), ...
            logical(toolboxes.active), string(toolboxes.library)};
         expected = {"tbone", testCase.existingSource, ...
            false, "tbone"};
         testCase.verifyEqual(returned, expected);
      end
   end
end
