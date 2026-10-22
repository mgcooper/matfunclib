classdef testSetupfile < matlab.unittest.TestCase
   %TESTSETUPFILE Activate a stamped toolbox beneath a dotted parent.

   methods (Test)
      function testDottedParentAndExcludedDescendants(testCase)
         % All fixture writes stay beneath the launcher's owned external temp root.
         import matlab.unittest.fixtures.PathFixture
         import matlab.unittest.fixtures.TemporaryFolderFixture
         repo = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(PathFixture(repo, 'IncludingSubfolders', true));
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         root = fullfile(fixture.Folder, 'my.projects', 'project');
         ordinary = {'code', fullfile('data.v1', 'child')};
         excluded = {'.git', '.svn', '.hidden', 'CVS', ...
            fullfile('.hidden', 'child'), fullfile('CVS', 'child')};
         folders = [ordinary, excluded];
         for k = 1:numel(folders)
            mkdir(fullfile(root, folders{k}))
         end
         copyfile(fullfile(repo, 'toolbox', 'setupfile.m'), root);

         % Restore the folder and environment after running the copied setup file.
         previous = pwd;
         testCase.addTeardown(@cd, previous);
         names = {'MATLAB_ACTIVE_PROJECT', 'MATLAB_ACTIVE_PROJECT_PATH', ...
            'MATLAB_ACTIVE_PROJECT_DATA_PATH'};
         for k = 1:numel(names)
            testCase.addTeardown(@setenv, names{k}, getenv(names{k}));
         end
         cd(root)
         testCase.verifyEqual(which('setupfile'), fullfile(root, 'setupfile.m'))
         setupfile

         % A dot above the root or inside a name cannot remove ordinary code.
         returned = strsplit(path, pathsep);
         expected = [{root}, cellfun(@(x) fullfile(root, x), ...
            ordinary, 'UniformOutput', false)];
         testCase.verifyTrue(all(ismember(expected, returned)))
         expected = cellfun(@(x) fullfile(root, x), excluded, ...
            'UniformOutput', false);
         testCase.verifyFalse(any(ismember(expected, returned)))
         testCase.verifyEqual(getenv('MATLAB_ACTIVE_PROJECT_PATH'), root)
      end
   end
end
