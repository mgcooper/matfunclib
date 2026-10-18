classdef testIsoctave < matlab.unittest.TestCase
   %TESTISOCTAVE MATLAB detection and public caller resolution without liboctave.
   % The expected MATLAB result is false. Octave qualification runs separately.

   properties
      % The source root stays available after each test isolates its path.
      repoRoot string
   end

   methods (TestClassSetup)
      function locateProject(testCase)
         %LOCATEPROJECT Resolve tracked sources without relying on the caller.
         import matlab.unittest.fixtures.PathFixture

         % Match the library suite setup before narrowing each test's path.
         testFolder = fileparts(mfilename('fullpath'));
         testCase.repoRoot = string(fileparts(fileparts(testFolder)));
         testCase.applyFixture(PathFixture(testCase.repoRoot, ...
            'IncludingSubfolders', true));
      end
   end

   methods (TestMethodSetup)
      function isolatePublicHelpers(testCase)
         %ISOLATEPUBLICHELPERS Exclude liboctave and sibling projects from calls.
         import matlab.unittest.fixtures.PathFixture
         import matlab.unittest.fixtures.TemporaryFolderFixture

         % Register restoration before changing the path or working folder.
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         savedPath = path;
         savedFolder = pwd;
         testCase.addTeardown(@path, savedPath);
         testCase.addTeardown(@cd, savedFolder);
         testCase.addTeardown(@() clear('isoctave', 'withcd'));
         cd(fixture.Folder)
         restoredefaultpath
         % Keep this test class available without restoring other product paths.
         addpath(fullfile(testCase.repoRoot, 'liblogic', 'test'))
         testCase.applyFixture(PathFixture( ...
            fullfile(testCase.repoRoot, 'liblogic')));
         testCase.applyFixture(PathFixture( ...
            fullfile(testCase.repoRoot, 'libsys')));
         clear('isoctave', 'withcd')
         rehash

         % Assert source resolution so an older helper cannot satisfy the tests.
         returned = string(which('isoctave'));
         expected = fullfile(testCase.repoRoot, 'liblogic', 'isoctave.m');
         testCase.assertEqual(returned, expected)
         returned = string(which('withcd'));
         expected = fullfile(testCase.repoRoot, 'libsys', 'withcd.m');
         testCase.assertEqual(returned, expected)
      end
   end

   methods (Test)
      function testMatlabBuiltinDetection(testCase)
         %TESTMATLABBUILTINDETECTION Keep the scalar logical result on repeat calls.
         % MATLAB has no OCTAVE_VERSION builtin, independent of the helper code.
         returned = isoctave();
         expected = false;
         testCase.verifyEqual(returned, expected)
         returned = isoctave();
         testCase.verifyEqual(returned, expected)
      end

      function testRetainedCallerWithoutLiboctave(testCase)
         %TESTRETAINEDCALLERWITHOUTLIBOCTAVE Exercise the actual withcd caller.
         % Build the target from pwd so filesystem aliases do not affect equality.
         start = string(pwd);
         target = fullfile(start, 'inside');
         mkdir(target)

         % The caller must enter the folder and restore it when its guard clears.
         guard = withcd(target);
         testCase.verifyClass(guard, 'onCleanup')
         returned = string(pwd);
         expected = target;
         testCase.verifyEqual(returned, expected)
         clear guard
         returned = string(pwd);
         expected = start;
         testCase.verifyEqual(returned, expected)
      end
   end
end
