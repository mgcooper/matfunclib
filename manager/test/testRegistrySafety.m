classdef testRegistrySafety < matlab.unittest.TestCase
   %TESTREGISTRYSAFETY Unit tests for manager registry hardening (juq.6).
   %
   % Every test redirects MATLAB_DIRECTORY_PATH to a fresh
   % temp folder, so the real registries in $HOME/MATLAB/directory are never
   % touched. The MATLAB_ACTIVE_* env family is saved and restored around
   % each test for the same reason.

   properties
      regDir string
      % Explicit scalar default: a bare typed struct property initializes
      % 0x0, and dot assignment into an empty struct errors.
      savedEnv struct = struct()
   end

   properties (Constant)
      % Env vars every test saves, redirects or mutates, and restores.
      % MATLAB_PROJECT_PATH is included because rmproject's name validation
      % scans that folder (validateProjectName -> projectdirectorylist).
      envNames = ["MATLAB_DIRECTORY_PATH", ...
         "MATLAB_PROJECT_PATH", "MATLAB_ACTIVE_PROJECT", ...
         "MATLAB_ACTIVE_PROJECT_PATH", "MATLAB_ACTIVE_PROJECT_DATA_PATH", ...
         "MATLAB_ACTIVE_PROJECT_TESTBED_PATH"]
   end

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         import matlab.unittest.fixtures.PathFixture

         % Put matfunclib on the path so the manager functions resolve from
         % the repo root.
         testFile = mfilename("fullpath");
         testFolder = fileparts(testFile);
         libraryFolder = fileparts(testFolder);
         projectFolder = fileparts(libraryFolder);
         testCase.applyFixture(PathFixture(projectFolder, ...
            "IncludingSubfolders", true));
      end
   end

   methods (TestMethodSetup)
      function redirectRegistries(testCase)
         import matlab.unittest.fixtures.TemporaryFolderFixture

         % Save the real env values, then point the registry path at a
         % fresh temp folder for this test.
         for name = testCase.envNames
            testCase.savedEnv.(matlab.lang.makeValidName(name)) = getenv(name);
         end
         testCase.addTeardown(@() testCase.restoreEnv())

         tmp = testCase.applyFixture(TemporaryFolderFixture);
         testCase.regDir = string(tmp.Folder);
         setenv('MATLAB_DIRECTORY_PATH', testCase.regDir);
         % Fixture project folders, so name validation that scans
         % MATLAB_PROJECT_PATH accepts the fixture names.
         setenv('MATLAB_PROJECT_PATH', testCase.regDir);
         mkdir(fullfile(testCase.regDir, "alpha"))
         mkdir(fullfile(testCase.regDir, "default"))
      end
   end

   methods (Access = private)
      function restoreEnv(testCase)
         for name = testCase.envNames
            setenv(name, testCase.savedEnv.(matlab.lang.makeValidName(name)));
         end
      end

      function projectlist = fixtureProjectList(testCase)
         % Two-row registry with the columns writeprjdirectory requires:
         % alpha (active) and the default row rmproject falls back to.
         folders = [fullfile(testCase.regDir, "alpha"); ...
            fullfile(testCase.regDir, "default")];
         projectlist = table( ...
            {'alpha'; 'default'}, ...
            cellstr(folders), ...
            {{}; {}}, ...
            [true; false], ...
            cellstr(folders), ...
            VariableNames={'name', 'folder', 'activefiles', ...
            'activeproject', 'activefolder'});
      end
   end

   methods (Test)
      function testPrjRoundTripAndFirstWrite(testCase)
         % A first write into a fresh folder must succeed (the old code's
         % unconditional copyfile backup errored without a canonical file),
         % and the round trip must come back from the canonical source.
         expected = testCase.fixtureProjectList();
         writeprjdirectory(expected)
         [returned, source] = readprjdirectory();
         testCase.verifyEqual(returned.name, expected.name)
         testCase.verifyEqual(source, 'canonical')
      end

      function testPrjEmptyWriteRefused(testCase)
         % An empty table must be refused with a warning, leaving the
         % canonical registry intact.
         expected = testCase.fixtureProjectList();
         writeprjdirectory(expected)
         testCase.verifyWarning( ...
            @() writeprjdirectory(expected(1:0, :)), ...
            'matfunclib:writeprjdirectory:emptyWrite')
         returned = readprjdirectory();
         testCase.verifyEqual(returned.name, expected.name)
      end

      function testPrjMissingFieldsRejected(testCase)
         badTable = table({'alpha'}, VariableNames={'name'});
         testCase.verifyError( ...
            @() writeprjdirectory(badTable), ...
            'matfunclib:writeprjdirectory:missingFields')
      end

      function testPrjBackupFallback(testCase)
         % Corrupting the canonical file must fall back to the newest
         % tp*.mat backup (created by the second write).
         expected = testCase.fixtureProjectList();
         writeprjdirectory(expected)
         writeprjdirectory(expected)   % second write backs up the first
         canonical = fullfile(testCase.regDir, "projectdirectory.mat");
         writelines("corrupt", canonical)
         [returned, source] = testCase.verifyWarning( ...
            @() readprjdirectory(), ...
            'matfunclib:readprjdirectory:canonicalFailed');
         testCase.verifyEqual(returned.name, expected.name)
         testCase.verifyEqual(source, 'backup')
      end

      function testPrjHelperErrorNotMisdiagnosed(testCase)
         % A failing helper inside the canonical read must propagate,
         % not be misdiagnosed as an unreadable file. On a path holding
         % manager alone, the undefined isoctave helper once triggered
         % the backup fallback over good canonical data (2026-09-05
         % incident). The test copies the actual reader beside a throwing
         % private isoctave stub. The stub's error must surface even though
         % canonical and backup files both contain valid data.
         import matlab.unittest.fixtures.PathFixture
         import matlab.unittest.fixtures.TemporaryFolderFixture
         expected = testCase.fixtureProjectList();
         writeprjdirectory(expected)
         writeprjdirectory(expected)   % second write backs up the first
         canonical = fullfile(testCase.regDir, "projectdirectory.mat");
         backup = dir(fullfile(testCase.regDir, "tp*.mat"));
         testCase.assertNotEmpty(backup)
         returned = load(canonical, 'projectlist');
         testCase.assertEqual(returned.projectlist, expected)
         returned = load(fullfile(backup(1).folder, backup(1).name), ...
            'projectlist');
         testCase.assertEqual(returned.projectlist, expected)

         % A separate package selects the copied reader without shadowing
         % the maintained reader or changing any other manager caller.
         tmp = testCase.applyFixture(TemporaryFolderFixture);
         callerFolder = fullfile(tmp.Folder, "+isoctaveReaderFixture");
         privateFolder = fullfile(callerFolder, "private");
         mkdir(privateFolder)
         managerFolder = fileparts(fileparts(mfilename("fullpath")));
         copyfile(fullfile(managerFolder, "util", "readprjdirectory.m"), ...
            fullfile(callerFolder, "readprjdirectory.m"));
         writelines(["function tf = isoctave()"; ...
            "%ISOCTAVE Raise the helper error that the reader must preserve."; ...
            "error('fixture:isoctaveUnavailable', 'helper unavailable')"; ...
            "end"], fullfile(privateFolder, "isoctave.m"));
         testCase.applyFixture(PathFixture(tmp.Folder));

         % Clear the fixture function before use and before its path and
         % files are removed, so repeated suite runs cannot reuse it.
         testCase.addTeardown( ...
            @() clear('isoctaveReaderFixture.readprjdirectory'))
         clear isoctaveReaderFixture.readprjdirectory
         testCase.verifyError( ...
            @() isoctaveReaderFixture.readprjdirectory(canonical), ...
            'fixture:isoctaveUnavailable')
      end

      function testPrjWriteBackupHelperErrorPropagates(testCase)
         % A missing helper inside the write backup block must propagate,
         % not be masked as 'could not create backup', because the
         % canonical file would then be overwritten with no backup made
         % (same misclassification class as the read path). Shadow the
         % backup-path helper with a throwing stub ahead of it on the
         % path, then require writeprjdirectory to surface that error and
         % leave the canonical file unchanged.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         expected = testCase.fixtureProjectList();
         writeprjdirectory(expected)   % canonical exists, so backup runs
         canonical = fullfile(testCase.regDir, "projectdirectory.mat");
         before = dir(canonical);
         % The stub raises the exact identifier a genuinely missing
         % function raises, because the backup helper is called inside
         % the try and the guard rethrows only MATLAB:UndefinedFunction.
         tmp = testCase.applyFixture(TemporaryFolderFixture);
         writelines(["function p = gettmpdirectorypath()"; ...
            "error('MATLAB:UndefinedFunction', 'Unrecognized function.')"; ...
            "end"], fullfile(tmp.Folder, "gettmpdirectorypath.m"));
         testCase.addTeardown(@() rmpath(tmp.Folder))
         addpath(tmp.Folder, '-begin')
         rehash
         testCase.verifyError(@() writeprjdirectory(expected), ...
            'MATLAB:UndefinedFunction')
         after = dir(canonical);
         testCase.verifyEqual(after.datenum, before.datenum)
      end

      function testPrjNoUsableDirectoryErrors(testCase)
         % No canonical file and no backups: a clear error, not a
         % fabricated empty table.
         testCase.verifyError( ...
            @() readprjdirectory(), ...
            'matfunclib:readprjdirectory:noUsableDirectory')
      end

      function testTbReadBackupHelperErrorPropagates(testCase)
         % The toolbox reader carries the same guard as the project
         % reader: a missing helper in the backup block propagates
         % instead of failing further into the fallback. Force the
         % canonical read to fail (an unparseable CSV with no toolbox
         % columns), shadow the backup-block helper (mgetenv) with a stub
         % raising the missing-function identifier, and require the error
         % to surface.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         canonical = fullfile(testCase.regDir, "toolboxdirectory.csv");
         writelines("garbage", canonical)   % unparseable canonical
         tmp = testCase.applyFixture(TemporaryFolderFixture);
         writelines(["function v = mgetenv(name)"; ...
            "error('MATLAB:UndefinedFunction', 'Unrecognized function.')"; ...
            "end"], fullfile(tmp.Folder, "mgetenv.m"));
         testCase.addTeardown(@() rmpath(tmp.Folder))
         addpath(tmp.Folder, '-begin')
         rehash
         testCase.verifyError(@() readtbdirectory(char(canonical)), ...
            'MATLAB:UndefinedFunction')
      end

      function testTbWriteBackupHelperErrorPropagates(testCase)
         % The toolbox writer carries the same guard as the project
         % writer: a missing backup-path helper propagates instead of
         % being masked as 'could not create backup' before the canonical
         % file is overwritten with no backup made.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         toolboxes = table({'tb1'}, {'/src'}, true, "lib1", ...
            'VariableNames', {'name', 'source', 'active', 'library'});
         writetbdirectory(toolboxes)   % canonical exists, so backup runs
         canonical = fullfile(testCase.regDir, "toolboxdirectory.csv");
         before = dir(canonical);
         tmp = testCase.applyFixture(TemporaryFolderFixture);
         writelines(["function p = gettbbackuppath()"; ...
            "error('MATLAB:UndefinedFunction', 'Unrecognized function.')"; ...
            "end"], fullfile(tmp.Folder, "gettbbackuppath.m"));
         testCase.addTeardown(@() rmpath(tmp.Folder))
         addpath(tmp.Folder, '-begin')
         rehash
         testCase.verifyError(@() writetbdirectory(toolboxes), ...
            'MATLAB:UndefinedFunction')
         after = dir(canonical);
         testCase.verifyEqual(after.datenum, before.datenum)
      end

      function testBackupRotationCap(testCase)
         % The rotation helper keeps the requested number of newest files.
         for n = 1:6
            writelines("x", fullfile(testCase.regDir, "tp_fake" + n + ".mat"))
         end
         prunedirectorybackups(testCase.regDir, "tp*.mat", 3);
         returned = numel(dir(fullfile(testCase.regDir, "tp*.mat")));
         expected = 3;
         testCase.verifyEqual(returned, expected)
      end

      function testTbEmptyWriteStillGuarded(testCase)
         % Parity regression: the toolbox-side guard stays intact.
         emptyToolboxes = table( ...
            'Size', [0 4], ...
            'VariableTypes', {'cellstr', 'cellstr', 'logical', 'string'}, ...
            'VariableNames', {'name', 'source', 'active', 'library'});
         testCase.verifyWarning( ...
            @() writetbdirectory(emptyToolboxes), ...
            'matfunclib:writetbdirectory:emptyWrite')
      end

      function testSetprojectactiveEnvTrio(testCase)
         % setprojectactive writes exactly the canonical env trio.
         writeprjdirectory(testCase.fixtureProjectList())
         setprojectactive('default')
         setprojectactive('alpha')
         expectedFolder = char(fullfile(testCase.regDir, "alpha"));
         returned = getenv('MATLAB_ACTIVE_PROJECT');
         expected = 'alpha';
         testCase.verifyEqual(returned, expected)
         returned = getenv('MATLAB_ACTIVE_PROJECT_PATH');
         expected = expectedFolder;
         testCase.verifyEqual(returned, expected)
         returned = getenv('MATLAB_ACTIVE_PROJECT_DATA_PATH');
         expected = fullfile(expectedFolder, 'data');
         testCase.verifyEqual(returned, expected)
         % The removed _TESTBED_PATH variant must no longer be written.
         setenv('MATLAB_ACTIVE_PROJECT_TESTBED_PATH', '')
         setprojectactive('alpha')
         returned = getenv('MATLAB_ACTIVE_PROJECT_TESTBED_PATH');
         testCase.verifyEmpty(returned)
      end

      function testTbMissingFieldsRejected(testCase)
         % Like testPrjMissingFieldsRejected: writetbdirectory refuses a
         % table without the required columns.
         bad = table({'tb1'}, {'/src'}, VariableNames={'name', 'source'});
         testCase.verifyError(@() writetbdirectory(bad), ...
            'matfunclib:writetbdirectory:missingFields')
      end

      function testPrjBackupCopyFailureWarnsAndWrites(testCase)
         % A backup destination under a missing parent makes the copy
         % fail. writeprjdirectory warns and still writes the canonical
         % file (matfunclib-juq.25).
         projectlist = testCase.fixtureProjectList();
         writeprjdirectory(projectlist)
         projectlist.name{1} = 'alpha2';
         projectlist.activeproject(:) = false;
         badbackup = fullfile(testCase.regDir, "nowhere", "tp_backup.mat");
         testCase.verifyWarning( ...
            @() writeprjdirectory(projectlist, badbackup), ...
            'matfunclib:writeprjdirectory:backupFailed')
         returned = readprjdirectory().name;
         expected = projectlist.name;
         testCase.verifyEqual(returned, expected)
      end

      function testTbBackupCopyFailureWarnsAndWrites(testCase)
         % The same failure branch through writetbdirectory: the
         % CSV-to-MAT backup cannot be saved under a missing parent, so
         % the writer warns and still writes the CSV.
         toolboxes = table({'tb1'}, {'/src'}, true, "lib1", ...
            VariableNames={'name', 'source', 'active', 'library'});
         canonical = char(fullfile(testCase.regDir, "toolboxdirectory.csv"));
         writetbdirectory(toolboxes, canonical)
         toolboxes.name{1} = 'tb2';
         badbackup = fullfile(testCase.regDir, "nowhere", "tbd_backup.mat");
         testCase.verifyWarning( ...
            @() writetbdirectory(toolboxes, canonical, badbackup), ...
            'matfunclib:writetbdirectory:backupFailed')
         returned = readtbdirectory(canonical).name;
         expected = toolboxes.name;
         testCase.verifyEqual(returned, expected)
      end

      function testBackupHelperBranches(testCase)
         % backupdirectoryfile skips a missing or zero-byte canonical
         % file, copies a good one, warns on a failed copy, and rethrows
         % an UndefinedFunction from the backup maker.
         canonical = fullfile(testCase.regDir, "registry.dat");
         backup = fullfile(testCase.regDir, "registry.bak");
         returned = backupdirectoryfile(canonical, backup, "unit");
         expected = false;
         testCase.verifyEqual(returned, expected)

         fid = fopen(canonical, 'w');
         fclose(fid);
         returned = backupdirectoryfile(canonical, backup, "unit");
         testCase.verifyEqual(returned, expected)
         returned = isfile(backup);
         testCase.verifyEqual(returned, expected)

         writelines("payload", canonical)
         returned = testCase.verifyWarningFree( ...
            @() backupdirectoryfile(canonical, backup, "unit"));
         expected = true;
         testCase.verifyEqual(returned, expected)
         returned = isfile(backup);
         testCase.verifyEqual(returned, expected)

         badbackup = fullfile(testCase.regDir, "nowhere", "registry.bak");
         returned = testCase.verifyWarning( ...
            @() backupdirectoryfile(canonical, badbackup, "unit"), ...
            'matfunclib:unit:backupFailed');
         expected = false;
         testCase.verifyEqual(returned, expected)

         undefined = @(varargin) error('MATLAB:UndefinedFunction', 'gone');
         testCase.verifyError( ...
            @() backupdirectoryfile(canonical, backup, "unit", undefined), ...
            'MATLAB:UndefinedFunction')
      end

      function testTbWriteBacksUpAndPrunes(testCase)
         % A real toolbox write round-trips, backs up the prior CSV, and
         % rotates the tbd_*.mat pool down to the cap.
         toolboxes = table({'b17'}, {'somewhere'}, false, "hydro", ...
            VariableNames={'name', 'source', 'active', 'library'});
         writetbdirectory(toolboxes)
         for n = 1:30
            writelines("x", fullfile(testCase.regDir, "tbd_fake" + n + ".mat"))
         end
         writetbdirectory(toolboxes)   % backs up, writes, prunes
         returned = numel(dir(fullfile(testCase.regDir, "tbd_*.mat")));
         expected = 25;
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(readtbdirectory().name, toolboxes.name)
      end

      function testPrjSelfReadRewrite(testCase)
         % The nargin<1 form re-reads the current directory and re-writes
         % it unchanged.
         expected = testCase.fixtureProjectList();
         writeprjdirectory(expected)
         writeprjdirectory()
         returned = readprjdirectory();
         testCase.verifyEqual(returned.name, expected.name)
      end

      function testCorruptBackupTierErrors(testCase)
         % A corrupt canonical file plus a corrupt backup exhausts both
         % tiers: the backup-restore warning fires and the final error is
         % the rebuild-guidance error.
         writelines("corrupt", ...
            fullfile(testCase.regDir, "projectdirectory.mat"))
         writelines("corrupt", fullfile(testCase.regDir, "tp_bad.mat"))
         testCase.verifyError( ...
            @() readprjdirectory(), ...
            'matfunclib:readprjdirectory:noUsableDirectory')
      end

      function testRotationDeleteFailureWarns(testCase)
         % A write-protected folder makes deletion fail: the helper warns
         % per file and keeps going instead of erroring.
         subdir = fullfile(testCase.regDir, "locked");
         mkdir(subdir)
         for n = 1:3
            writelines("x", fullfile(subdir, "tp_fake" + n + ".mat"))
         end
         fileattrib(subdir, '-w')
         testCase.addTeardown(@() fileattrib(subdir, '+w'))
         testCase.verifyWarning( ...
            @() prunedirectorybackups(subdir, "tp*.mat", 1), ...
            'matfunclib:prunedirectorybackups:deleteFailed')
      end

      function testRmprojectActiveFallsBackToDefault(testCase)
         % Removing the active project reassigns default and fixes the env
         % name (the old code set a misspelled variable). The path vars
         % deliberately keep the removed project's still-existing folders:
         % blanking them would break readers for which a set-but-empty var
         % counts as usable (cddata's isenv guard).
         writeprjdirectory(testCase.fixtureProjectList())
         setprojectactive('alpha')
         expected = getenv('MATLAB_ACTIVE_PROJECT_PATH');
         rmproject('alpha')
         returned = readprjdirectory();
         testCase.verifyFalse(any(strcmp(returned.name, 'alpha')))
         testCase.verifyTrue( ...
            returned.activeproject(strcmp(returned.name, 'default')))
         testCase.verifyEqual(getenv('MATLAB_ACTIVE_PROJECT'), 'default')
         testCase.verifyEqual(getenv('MATLAB_ACTIVE_PROJECT_PATH'), expected)
      end
   end
end
