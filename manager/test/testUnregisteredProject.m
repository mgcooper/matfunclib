classdef testUnregisteredProject < matlab.unittest.TestCase
   %TESTUNREGISTEREDPROJECT Report unknown names before folder indexing.

   properties
      folder
   end

   properties (TestParameter)
      entry = {'activefolder', 'namespace', 'activate'}
   end

   methods (TestClassSetup)
      function addProject(testCase)
         % Use checkout helpers rather than the personal manager installation.
         root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root, ...
            'IncludingSubfolders', true));
      end
   end

   methods (TestMethodSetup)
      function redirectRegistry(testCase)
         % Every lookup uses an isolated registry and restores the environment.
         fixture = testCase.applyFixture( ...
            matlab.unittest.fixtures.TemporaryFolderFixture);
         testCase.folder = fixture.Folder;
         prior = getenv('MATLAB_DIRECTORY_PATH');
         testCase.addTeardown(@() setenv('MATLAB_DIRECTORY_PATH', prior));
         setenv('MATLAB_DIRECTORY_PATH', testCase.folder);
         projectlist = table({'registered'}, {testCase.folder}, ...
            false, false, {testCase.folder}, 'VariableNames', ...
            {'name', 'folder', 'activefiles', 'activeproject', 'activefolder'});
         writeprjdirectory(projectlist);
      end
   end

   methods (Test)
      function unknownNameHasOneError(testCase, entry)
         % All public entry points must retain the requested name in the error.
         name = 'missing-project';
         try
            if strcmp(entry, 'activate')
               activate(name, 'asproject', true);
            else
               getprojectfolder(name, entry);
            end
            testCase.assertFail('An unregistered project must fail.');
         catch exception
            testCase.verifyEqual(exception.identifier, ...
               'matfunclib:getprojectfolder:notRegistered');
            testCase.verifySubstring(exception.message, name);
         end
      end

      function registeredFolderStillResolves(testCase)
         % A matching row keeps both public folder meanings.
         returned = getprojectfolder('registered');
         expected = testCase.folder;
         testCase.verifyEqual(returned, expected);
         returned = getprojectfolder('registered', 'namespace');
         expected = fullfile(testCase.folder, 'registered');
         testCase.verifyEqual(returned, expected);
      end
   end
end
