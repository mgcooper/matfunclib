classdef testMakeContents < matlab.unittest.TestCase
   %TESTMAKECONTENTS Pin standalone contents generation and file preservation.
   %
   % Each case copies only the required native helpers into an owned temporary
   % project. Source-template files and user project state remain untouched.

   properties
      % The source is read-only; each method's fixture owns its generated files.
      TemplateRoot
      Scratch
   end

   properties (TestParameter)
      % Ancestor names must not become part of a qualified MATLAB function name.
      FolderName = struct('mixedCase', 'MiXeD', ...
         'spaces', 'Name With Spaces', 'singleQuote', 'Name''s', ...
         'doubleQuote', 'Name"Quoted"', 'dotted', 'parent.v1')
      BackupMode = {'default', '-backup', '-nobackup'}
      Existing = {false, true}
      PartialWrite = {false, true}
   end

   methods (TestClassSetup)
      function locateTemplate(testCase)
         % Resolve source files from this suite so callers need no startup file.
         import matlab.unittest.fixtures.PathFixture
         testCase.TemplateRoot = fileparts(fileparts(mfilename('fullpath')));
         testCase.applyFixture(PathFixture( ...
            fullfile(testCase.TemplateRoot, 'toolbox')));
      end
   end

   methods (TestMethodSetup)
      function ownScratch(testCase)
         % The launcher pins tempdir beneath its one external mktemp root.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         testCase.Scratch = fixture.Folder;
      end
   end

   methods (Test)
      function createsMissingIndexesAndRepeats(testCase, FolderName)
         % Missing indexes must be created with exact names under all path forms.
         root = testCase.makeFixture(FolderName);
         package = fullfile(root, 'toolbox', '+tbx', '+MiXeD');
         before = testCase.temporaryEntries();
         returned = tbx.MiXeD.sample(7);
         expected = 7;
         testCase.verifyEqual(returned, expected)
         tbx.internal.makecontents('-nobackup');
         target = fullfile(package, 'Contents.m');
         testCase.verifyTrue(isfile(target))
         first = string(fileread(target));
         returned = regexp(first, ...
            '(?m)^%\s+tbx\.MiXeD\.sample\s+-', 'match');
         testCase.verifyNumElements(returned, 1)

         % Repeat generation must preserve the listing and ordinary inputs.
         tbx.internal.makecontents('-nobackup');
         second = string(fileread(target));
         returned = testCase.withoutTimestamp(second);
         expected = testCase.withoutTimestamp(first);
         testCase.verifyEqual(returned, expected)
         returned = fileread(fullfile(package, 'notes.txt'));
         expected = sprintf('preserved input\n');
         testCase.verifyEqual(returned, expected)
         testCase.verifyFalse(contains(second, 'sample~'))
         testCase.verifyFalse(contains(second, 'sample.mexa64'))
         returned = testCase.temporaryEntries();
         expected = before;
         testCase.verifyEqual(returned, expected)
      end

      function backupModesPreserveTheOldIndex(testCase, BackupMode)
         % Both explicit/default backup modes retain the original, while the
         % no-backup mode must leave no dated or temporary copy.
         root = testCase.makeFixture('backupCase');
         package = fullfile(root, 'toolbox', '+tbx', '+MiXeD');
         original = fullfile(package, 'Contents.m');
         writelines('% ORIGINAL INDEX', original);
         originalText = fileread(original);
         before = testCase.temporaryEntries();
         if strcmp(BackupMode, 'default')
            tbx.internal.makecontents;
         else
            tbx.internal.makecontents(BackupMode);
         end
         backups = dir(fullfile(package, 'Contents_*.m'));
         if strcmp(BackupMode, '-nobackup')
            testCase.verifyEmpty(backups)
         else
            testCase.assertNumElements(backups, 1)
            returned = fileread(fullfile(backups.folder, backups.name));
            expected = originalText;
            testCase.verifyEqual(returned, expected)
         end
         testCase.verifyFalse(contains(fileread(original), 'ORIGINAL INDEX'))
         returned = testCase.temporaryEntries();
         expected = before;
         testCase.verifyEqual(returned, expected)
      end

      function restoresAfterWriterFailure(testCase, Existing, PartialWrite)
         % A deterministic private-writer failure exercises preservation
         % without depending on platform-specific file permission errors.
         root = testCase.makeFixture('failureCase');
         package = fullfile(root, 'toolbox', '+tbx');
         original = fullfile(package, 'Contents.m');
         if Existing
            writelines('% ORIGINAL INDEX', original);
            originalText = fileread(original);
         end
         writer = [
            "function updatecontents"
            "   %UPDATECONTENTS Inject the prescribed fixture failure."
            "   % Fail deterministically to check the caller's restoration."
         ];
         if PartialWrite
            writer(end+1) = "   writelines('% PARTIAL', 'Contents.m');";
         end
         writer = [writer; ...
            "   error('template:test:forcedFailure', 'Prescribed failure.');"; ...
            "end"];
         writelines(writer, fullfile(package, '+internal', 'private', ...
            'updatecontents.m'));
         rehash;
         before = testCase.temporaryEntries();
         originalFolder = pwd;
         testCase.verifyError(@() tbx.internal.makecontents('-nobackup'), ...
            'template:test:forcedFailure')

         % An old index survives byte-for-byte; a partial new one disappears.
         if Existing
            returned = fileread(original);
            expected = originalText;
            testCase.verifyEqual(returned, expected)
         else
            testCase.verifyFalse(isfile(original))
         end
         returned = pwd;
         expected = originalFolder;
         testCase.verifyEqual(returned, expected)
         returned = testCase.temporaryEntries();
         expected = before;
         testCase.verifyEqual(returned, expected)
      end

      function handlesEmptyPackagesWithoutExternalHelpers(testCase)
         % Package directories without M-files need no index or dependency.
         root = testCase.makeFixture('emptyCase');
         emptyPackage = fullfile(root, 'toolbox', '+tbx', '+empty');
         mkdir(emptyPackage)
         testCase.verifyEmpty(which('arraymap'))
         testCase.verifyEmpty(which('tempfile'))
         tbx.internal.makecontents('-nobackup');
         testCase.verifyFalse(isfile(fullfile(emptyPackage, 'Contents.m')))
      end

      function plainFolderAndLiteralFilters(testCase)
         % Private-helper probes cover unqualified folder names and the changed
         % literal/scalar filters while keeping those helpers private in use.
         root = testCase.makeFixture('plainCase');
         internal = fullfile(root, 'toolbox', '+tbx', '+internal');
         writelines([
            "function entries = readEntries(folder, varargin)"
            "   %READENTRIES Exercise the copied private filter helper."
            "   % The wrapper exposes only the fixture's private function."
            "   entries = getcontents(char(folder), varargin{:});"
            "end"], fullfile(internal, 'readEntries.m'));
         writelines([
            "function writeIndex(folder)"
            "   %WRITEINDEX Exercise an ordinary folder without a package."
            "   % Keep the writer's current-folder requirement explicit."
            "   guard = withcd(folder);"
            "   updatecontents;"
            "   clear guard"
            "end"], fullfile(internal, 'writeIndex.m'));
         plain = fullfile(root, 'ordinary.v1');
         mkdir(plain)
         copyfile(fullfile(root, 'toolbox', '+tbx', '+MiXeD', 'sample.m'), ...
            fullfile(plain, 'sample.m'));
         writelines('match', fullfile(plain, 'match.txt'));
         rehash;
         returned = tbx.internal.readEntries(plain, ...
            'filter', 'match', 'path', 'full');
         expected = {fullfile(plain, 'match.txt')};
         testCase.verifyEqual(returned, expected)
         testCase.verifyError(@() tbx.internal.readEntries(plain, ...
            'rec', [true false]), 'iosr:getContents:invalidRec')
         testCase.verifyError(@() tbx.internal.readEntries(plain, ...
            'sort', [true false]), 'iosr:getContents:invalidSoftFlag')
         tbx.internal.writeIndex(plain);
         returned = regexp(string(fileread(fullfile(plain, 'Contents.m'))), ...
            '(?m)^%\s+sample\s+-', 'match');
         testCase.verifyNumElements(returned, 1)
      end
   end

   methods (Access = private)
      function root = makeFixture(testCase, folderName)
         % Copy the actual required dependency closure into one disposable root.
         import matlab.unittest.fixtures.PathFixture
         root = fullfile(testCase.Scratch, folderName);
         internal = fullfile(root, 'toolbox', '+tbx', '+internal');
         mkdir(fullfile(internal, 'private'))
         source = fullfile(testCase.TemplateRoot, 'toolbox', '+tbx', ...
            '+internal');
         copyfile(fullfile(source, 'makecontents.m'), internal);
         helpers = ["backupfile", "getcontents", "isoctave", "listfiles", ...
            "mpackagefolders", "rmdotfolders", "toolboxpath", ...
            "updatecontents", "withcd"];
         for helper = helpers
            copyfile(fullfile(source, 'private', helper + ".m"), ...
               fullfile(internal, 'private'));
         end

         % The known function and excluded file types give the index an oracle.
         package = fullfile(root, 'toolbox', '+tbx', '+MiXeD');
         mkdir(package)
         writelines([
            "function value = sample(value)"
            "   %SAMPLE Return the prescribed fixture value."
            "   % A branchless identity makes the fixture independently runnable."
            "end"], fullfile(package, 'sample.m'));
         writelines('% temporary', fullfile(package, 'sample~.m'));
         writelines('compiled placeholder', fullfile(package, 'sample.mexa64'));
         writelines('preserved input', fullfile(package, 'notes.txt'));
         testCase.applyFixture(PathFixture(fullfile(root, 'toolbox')));
         rehash;
      end

      function entries = temporaryEntries(~)
         % Check the temp root itself so private backup files cannot escape.
         found = dir(tempdir);
         entries = sort(string({found.name}));
      end

      function text = withoutTimestamp(~, text)
         % The native index retains its timestamp; compare only stable content.
         text = regexprep(text, ...
            '(?m)^%   This file was generated by updatecontents\.m.*$', '');
      end
   end
end
