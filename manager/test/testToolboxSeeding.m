classdef testToolboxSeeding < matlab.unittest.TestCase
   %TESTTOOLBOXSEEDING Preserve existing projects during template adoption.
   %
   % Tests use real copy, namespace, registry and Project functions. Only
   % interactive input and explicitly injected rewrite failures are shadowed.
   % TemporaryFolderFixture inherits the runner's isolated TMPDIR.

   properties
      root string
      projectRoot string
      templateRoot string
      registryRoot string
      originalRoot string
      savedEnv cell
   end

   properties (Constant)
      envNames = ["MATLAB_PROJECT_PATH", "MATLAB_TOOLBOX_TEMPLATE_PATH", ...
         "MATLAB_DIRECTORY_PATH", "MATLAB_HOME_PATH", ...
         "MATLAB_ACTIVE_PROJECT", "MATLAB_ACTIVE_PROJECT_PATH", ...
         "MATLAB_ACTIVE_PROJECT_DATA_PATH", "MATLAB_ACTIVE_PROJECT_TESTBED_PATH"]
   end

   properties (TestParameter)
      % Even a one-letter hidden filename represents existing project work.
      HiddenName = {'.gitignore', '.x'}
   end

   methods (TestClassSetup)
      function addProjectToPath(testCase)
         % Resolve shipped dependencies without startup or a personal path.
         import matlab.unittest.fixtures.PathFixture
         repo = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(PathFixture(repo, ...
            'IncludingSubfolders', true));
      end
   end

   methods (TestMethodSetup)
      function createIsolatedTree(testCase)
         % Install restoration before changing environment or writing fixtures.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         testCase.savedEnv = cellfun(@getenv, cellstr(testCase.envNames), ...
            'UniformOutput', false);
         testCase.addTeardown(@() testCase.restoreEnvironment());
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         folder = java.io.File(fixture.Folder);
         testCase.root = string(folder.getCanonicalPath());
         testCase.addTeardown(@() closeprojectunder(testCase.root));
         testCase.projectRoot = fullfile(testCase.root, "Parent's Dotted.folder");
         testCase.templateRoot = fullfile(testCase.root, "Template Source");
         testCase.registryRoot = fullfile(testCase.root, "directory");
         testCase.originalRoot = fullfile(testCase.projectRoot, "Existing");
         mkdir(testCase.originalRoot)
         mkdir(fullfile(testCase.projectRoot, 'OtherProject'))
         mkdir(testCase.registryRoot)
         mkdir(fullfile(testCase.templateRoot, "toolbox", "+tbx"))
         mkdir(fullfile(testCase.templateRoot, "sandbox"))
         setenv('MATLAB_PROJECT_PATH', testCase.projectRoot)
         setenv('MATLAB_TOOLBOX_TEMPLATE_PATH', testCase.templateRoot)
         setenv('MATLAB_DIRECTORY_PATH', testCase.registryRoot)
         setenv('MATLAB_HOME_PATH', testCase.root)
         for name = testCase.envNames(5:end)
            setenv(name, '')
         end

         % Literal expected files distinguish copied tooling from private work.
         writelines(["function value = seedvalue"; "value = 42;"; "end"], ...
            fullfile(testCase.templateRoot, "toolbox", "+tbx", "seedvalue.m"));
         writelines(["function value = callseed"; ...
            "value = tbx.seedvalue();"; "end"], ...
            fullfile(testCase.templateRoot, "callseed.m"));
         writelines("template scratch", ...
            fullfile(testCase.templateRoot, "sandbox", "notes.txt"));
         writelines("legacy template Project", ...
            fullfile(testCase.templateRoot, "ToolboxTemplate.prj"));
         mkdir(fullfile(testCase.originalRoot, "sandbox"))
         writelines("personal scratch", ...
            fullfile(testCase.originalRoot, "sandbox", "notes.txt"));
         writelines("source = 'tbx.mustStay';", ...
            fullfile(testCase.originalRoot, "personal.m"));
         writelines("unrelated = true", ...
            fullfile(testCase.originalRoot, "personal.toml"));
         buildprojectdirectory('fresh');
      end
   end

   methods (Test)
      function testBareNameCopyReturnsDestination(testCase)
         % Names and full paths must expose the same actual copy destination.
         source = testCase.snapshot(testCase.templateRoot);
         returned = copytoolboxtemplate('NewCopy');
         expected = fullfile(testCase.projectRoot, "NewCopy");
         testCase.verifyEqual(string(returned.PROJECT_FOLDER_PATH), expected)
         testCase.verifyTrue(returned.WAS_COPIED)
         testCase.verifyFalse(returned.PROJECT_FOLDER_EXISTS)
         testCase.verifyTrue(isfolder(fullfile(expected, "sandbox")))
         testCase.verifyFalse(isfile(fullfile(expected, "sandbox", "notes.txt")))
         testCase.verifyFalse(isfile(fullfile(expected, "ToolboxTemplate.prj")))
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testSafeCopyPreservesExistingFiles(testCase)
         % safecopy must win over forcecopy even for an existing bare name.
         original = testCase.snapshot(testCase.originalRoot);
         returned = copytoolboxtemplate("Existing", ...
            safecopy=true, forcecopy=true);
         expected = testCase.originalRoot;
         testCase.verifyEqual(string(fileparts(returned.PROJECT_FOLDER_PATH)), ...
            expected)
         testCase.verifyNotEqual(string(returned.PROJECT_FOLDER_PATH), expected)
         testCase.verifyEqual(testCase.snapshot(testCase.originalRoot, ...
            string(returned.PROJECT_FOLDER_PATH)), original)
      end

      function testForceCopyPreservesSandboxAndProjectState(testCase)
         % A colliding template scratch filename must not overwrite user work.
         mkdir(fullfile(testCase.originalRoot, "resources", "project"))
         writelines("owner identity", fullfile(testCase.originalRoot, "Owner.prj"));
         writelines("owner legacy name", ...
            fullfile(testCase.originalRoot, "ToolboxTemplate.prj"));
         writelines("owner metadata", ...
            fullfile(testCase.originalRoot, "resources", "project", "identity.xml"));
         original = testCase.snapshot(testCase.originalRoot);
         source = testCase.snapshot(testCase.templateRoot);
         returned = copytoolboxtemplate(testCase.originalRoot, forcecopy=true);
         expected = testCase.originalRoot;
         testCase.verifyEqual(string(returned.PROJECT_FOLDER_PATH), expected)
         testCase.verifySavedFiles(testCase.originalRoot, original)
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testHiddenOnlyDestinationRequiresSafeCopy(testCase, HiddenName)
         % An existing ignore policy must not be overwritten without force.
         testCase.useMaintainedTemplate()
         folder = fullfile(testCase.projectRoot, 'HiddenCopy');
         mkdir(folder)
         writelines("/owner-only/", fullfile(folder, HiddenName));
         original = testCase.snapshot(folder);
         source = testCase.snapshot(testCase.templateRoot);
         testCase.verifyError(@() copytoolboxtemplate(folder), ...
            'custom:copytoolboxtemplate:destinationNotEmpty')
         testCase.verifyEqual(testCase.snapshot(folder), original)

         % A staged copy receives the template policy and leaves the owner copy.
         returned = copytoolboxtemplate(folder, safecopy=true);
         destination = string(returned.PROJECT_FOLDER_PATH);
         testCase.verifyNotEqual(destination, folder)
         testCase.verifyEqual(string(fileparts(destination)), folder)
         testCase.verifyEqual(testCase.snapshot(folder, destination), original)
         expected = sprintf('/release/*.mltbx\n');
         testCase.verifyEqual(fileread(fullfile(destination, '.gitignore')), ...
            expected)
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testHiddenOnlyAdoptionPreservesOriginal(testCase)
         % mkproject must stage a folder whose only file is an owner ignore rule.
         testCase.useMaintainedTemplate()
         testCase.answer('y')
         folder = fullfile(testCase.projectRoot, 'HiddenProject');
         mkdir(folder)
         writelines("/owner-only/", fullfile(folder, '.gitignore'));
         original = testCase.snapshot(folder);
         registry = testCase.snapshot(testCase.registryRoot);
         source = testCase.snapshot(testCase.templateRoot);
         [returned, destination] = mkproject('HiddenProject', maketoolbox=true);
         testCase.verifyTrue(all(structfun(@(flag) flag, returned)))
         testCase.verifyNotEqual(string(destination), folder)
         testCase.verifyEqual(string(fileparts(destination)), folder)
         testCase.verifyStagedNamespace(destination, 'HiddenProject')
         testCase.verifyEqual(testCase.snapshot(folder, string(destination)), ...
            original)
         expected = sprintf('/release/*.mltbx\n');
         testCase.verifyEqual(fileread(fullfile(destination, '.gitignore')), ...
            expected)
         testCase.verifyEqual(testCase.snapshot(testCase.registryRoot), registry)
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testReleaseArtifactsUseCopiedIgnorePolicy(testCase)
         % Git must use the copied rule without personal or system ignore rules.
         testCase.assumeTrue(isunix, ...
            'Git configuration isolation uses the POSIX env command.')
         testCase.useMaintainedTemplate()
         mkdir(fullfile(testCase.templateRoot, '.git'))
         writelines("source Git state", ...
            fullfile(testCase.templateRoot, '.git', 'config'));
         writelines("source Finder state", ...
            fullfile(testCase.templateRoot, '.DS_Store'));
         source = testCase.snapshot(testCase.templateRoot);
         copied = copytoolboxtemplate('ReleasePolicy');
         destination = string(copied.PROJECT_FOLDER_PATH);
         expected = sprintf('/release/*.mltbx\n');
         testCase.verifyEqual(fileread(fullfile(destination, '.gitignore')), ...
            expected)
         testCase.verifyFalse(isfolder(fullfile(destination, '.git')))
         testCase.verifyFalse(isfile(fullfile(destination, '.DS_Store')))

         % Marker files test Git matching without rerunning accepted packaging.
         mkdir(fullfile(destination, 'release'))
         writelines("package marker", ...
            fullfile(destination, 'release', 'example.mltbx'));
         writelines("release notes", ...
            fullfile(destination, 'release', 'README.md'));
         writelines("outside release", fullfile(destination, 'example.mltbx'));
         escapedQuote = string(char([39 34 39 34 39]));
         quoted = "'" + replace(destination, "'", escapedQuote) + "'";
         command = "env GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null " ...
            + "git -c core.excludesFile=/dev/null -C " + quoted + " ";
         [status, message] = system(command + "init -q --template=");
         testCase.assertEqual(status, 0, message)
         [returned, message] = system(command + ...
            "check-ignore --no-index --quiet -- release/example.mltbx");
         expected = 0;
         testCase.verifyEqual(returned, expected, message)
         [returned, message] = system(command + ...
            "check-ignore --no-index --quiet -- release/README.md");
         expected = 1;
         testCase.verifyEqual(returned, expected, message)
         [returned, message] = system(command + ...
            "check-ignore --no-index --quiet -- example.mltbx");
         testCase.verifyEqual(returned, expected, message)
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testSourceProjectStateFailsBeforeCopy(testCase)
         % Project metadata belongs to a destination, never to its template.
         mkdir(fullfile(testCase.templateRoot, "resources"))
         source = testCase.snapshot(testCase.templateRoot);
         testCase.verifyError(@() copytoolboxtemplate('Rejected'), ...
            'custom:copytoolboxtemplate:templateContainsProjectState')
         testCase.verifyFalse(isfolder(fullfile(testCase.projectRoot, "Rejected")))
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testSourceOverlapFailsBeforeCopy(testCase)
         % Reject alias paths before any copy can modify the maintained source.
         source = testCase.snapshot(testCase.templateRoot);
         testCase.verifyError(@() copytoolboxtemplate( ...
            fullfile(testCase.templateRoot, '.'), forcecopy=true), ...
            'custom:copytoolboxtemplate:overlappingPaths')
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testMissingTemplateFailsWithoutDestination(testCase)
         % A missing source must fail before creating a new project folder.
         setenv('MATLAB_TOOLBOX_TEMPLATE_PATH', ...
            fullfile(testCase.root, 'missing template'))
         testCase.verifyError(@() copytoolboxtemplate('Rejected'), ...
            'custom:copytoolboxtemplate:templateMissing')
         testCase.verifyFalse(isfolder(fullfile(testCase.projectRoot, 'Rejected')))
      end

      function testSymlinkAliasFailsBeforeCopy(testCase)
         % A source alias must fail the same overlap check as the source itself.
         testCase.assumeTrue(isunix, 'Symlink fixture requires the Unix ln tool.')
         alias = fullfile(testCase.root, 'template alias');
         escapedQuote = string(char([39 34 39 34 39]));
         quoted = "'" + replace([testCase.templateRoot, alias], ...
            "'", escapedQuote) + "'";
         [status, message] = system("ln -s " + quoted(1) + " " + quoted(2));
         testCase.assertEqual(status, 0, message)
         source = testCase.snapshot(testCase.templateRoot);
         testCase.verifyError(@() copytoolboxtemplate(alias, forcecopy=true), ...
            'custom:copytoolboxtemplate:overlappingPaths')
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testDeclinedAdoptionChangesNothing(testCase)
         % Declining must stop Project creation as well as copying and registration.
         testCase.answer('n')
         original = testCase.snapshot(testCase.originalRoot);
         registry = testCase.snapshot(testCase.registryRoot);
         source = testCase.snapshot(testCase.templateRoot);
         mkproject('Existing', 'maketoolbox', true);
         testCase.verifyEqual(testCase.snapshot(testCase.originalRoot), original)
         testCase.verifyEqual(testCase.snapshot(testCase.registryRoot), registry)
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testInvalidNamespaceFailsBeforeCreatingFiles(testCase)
         % A folder suffix must not be stripped into a different package name.
         original = testCase.snapshot(testCase.projectRoot);
         registry = testCase.snapshot(testCase.registryRoot);
         testCase.verifyError(@() mkproject('Invalid.', 'maketoolbox', true), ...
            'matfunclib:mkproject:invalidNamespace')
         testCase.verifyEqual(testCase.snapshot(testCase.projectRoot), original)
         testCase.verifyEqual(testCase.snapshot(testCase.registryRoot), registry)
         testCase.verifyFalse(isfolder(fullfile(testCase.projectRoot, 'Invalid.')))
      end

      function testStagedAdoptionAndRepeatPreserveIdentity(testCase)
         % Only each returned stage may change; existing identity is not imported.
         testCase.useMaintainedTemplate()
         testCase.answer('y')
         mkdir(fullfile(testCase.originalRoot, "resources", "project"))
         writelines("existing identity", ...
            fullfile(testCase.originalRoot, "Owner.prj"));
         writelines("existing metadata", ...
            fullfile(testCase.originalRoot, "resources", "project", "identity.xml"));
         original = testCase.snapshot(testCase.originalRoot);
         registry = testCase.snapshot(testCase.registryRoot);
         source = testCase.snapshot(testCase.templateRoot);
         [returned, destination] = mkproject("Existing", maketoolbox=true);
         testCase.verifyTrue(all(structfun(@(flag) flag, returned)))
         testCase.verifyStagedNamespace(destination, 'Existing')
         first = testCase.snapshot(destination);
         [returned, second] = mkproject('Existing', 'maketoolbox', true);
         testCase.verifyTrue(all(structfun(@(flag) flag, returned)))
         testCase.verifyNotEqual(string(second), string(destination))
         testCase.verifyStagedNamespace(second, 'Existing')
         testCase.verifyEqual(testCase.snapshot(destination), first)
         testCase.verifyEqual(testCase.snapshot(testCase.originalRoot, ...
            [string(destination), string(second)]), original)
         testCase.verifyEqual(testCase.snapshot(testCase.registryRoot), registry)
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testNewProjectUsesNativeRegistrationAndProject(testCase)
         % A fresh destination still follows the real manager and Project path.
         testCase.useMaintainedTemplate()
         source = testCase.snapshot(testCase.templateRoot);
         [returned, destination] = mkproject('SeedProject', 'maketoolbox', true);
         testCase.verifyTrue(all(structfun(@(flag) flag, returned)))
         expected = fullfile(testCase.projectRoot, "SeedProject");
         testCase.verifyEqual(string(destination), expected)
         project = matlab.project.rootProject();
         testCase.assertNotEmpty(project)
         testCase.verifyEqual(string(project.Name), "SeedProject")
         testCase.verifyTrue(isfolder(fullfile(destination, 'resources')))
         list = readprjdirectory();
         row = strcmp(list.name, 'SeedProject');
         testCase.verifyEqual(nnz(row), 1)
         testCase.verifyEqual(string(list.activefolder(row)), expected)
         returned = SeedProject.seedvalue();
         expected = 42;
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(testCase.snapshot(testCase.templateRoot), source)
      end

      function testExistingRegistrationWithoutToolboxStillWorks(testCase)
         % Ordinary adoption retains its explicit registration behavior.
         testCase.answer('y')
         original = testCase.snapshot(testCase.originalRoot);
         returned = mkproject('Existing', 'createMatlabProject', false);
         testCase.verifyTrue(all(structfun(@(flag) flag, returned)))
         list = readprjdirectory();
         testCase.verifyEqual(nnz(strcmp(list.name, 'Existing')), 1)
         testCase.verifyEqual(testCase.snapshot(testCase.originalRoot), original)
      end

      function testRewriteFailureRestoresNamespaceAndStops(testCase)
         % A real manager call must retain failure flags and leave its stage intact.
         testCase.answer('y')
         testCase.failRewrite('test:rewriteFailed')
         registry = testCase.snapshot(testCase.registryRoot);
         returned = testCase.verifyWarning( ...
            @() mkproject('Existing', 'maketoolbox', true), ...
            'matfunclib:mkproject:prefixReplacementFailed');
         testCase.verifyFalse(returned.replaceprefix)
         testCase.verifyFalse(returned.movenamespace)
         testCase.verifyFalse(returned.snapshot)
         testCase.verifyFailedStage()
         testCase.verifyEqual(testCase.snapshot(testCase.registryRoot), registry)
      end

      function testUndefinedFunctionPropagatesAfterRestoringNamespace(testCase)
         % Missing helper dependencies must remain visible to the caller.
         testCase.answer('y')
         testCase.failRewrite('MATLAB:UndefinedFunction')
         registry = testCase.snapshot(testCase.registryRoot);
         testCase.verifyError(@() mkproject('Existing', 'maketoolbox', true), ...
            'MATLAB:UndefinedFunction')
         testCase.verifyFailedStage()
         testCase.verifyEqual(testCase.snapshot(testCase.registryRoot), registry)
      end

      function testNamespaceCollisionFailsWithoutRewriting(testCase)
         % An occupied destination package must fail before namespace changes.
         testCase.answer('y')
         mkdir(fullfile(testCase.templateRoot, 'toolbox', '+Existing'))
         writelines('collision', fullfile(testCase.templateRoot, ...
            'toolbox', '+Existing', 'owner.txt'));
         registry = testCase.snapshot(testCase.registryRoot);
         testCase.verifyError(@() mkproject('Existing', 'maketoolbox', true), ...
            'matfunclib:mkproject:namespaceDestination')
         testCase.verifyEqual(testCase.snapshot(testCase.registryRoot), registry)
         returned = fileread(fullfile(testCase.originalRoot, 'personal.m'));
         expected = sprintf('source = ''tbx.mustStay'';\n');
         testCase.verifyEqual(returned, expected)
      end

      function testSnapshotFailureCannotRegisterOrCreateProject(testCase)
         % Missing snapshot metadata is a native failure, never a successful seed.
         testCase.useMaintainedTemplate()
         delete(fullfile(testCase.templateRoot, 'tooling-sources.json'))
         registry = testCase.snapshot(testCase.registryRoot);
         testCase.verifyError( ...
            @() mkproject('InvalidSnapshot', 'maketoolbox', true), ...
            'toolingsnapshot:drift')
         testCase.verifyEqual(testCase.snapshot(testCase.registryRoot), registry)
         destination = fullfile(testCase.projectRoot, 'InvalidSnapshot');
         testCase.verifyEmpty(dir(fullfile(destination, '*.prj')))
         testCase.verifyFalse(isfolder(fullfile(destination, 'resources')))
      end

      function testLocalToolCopyDoesNotChangeMaintainedSource(testCase)
         % An earlier local tool on the path must not select its parent as source.
         import matlab.unittest.fixtures.PathFixture
         testCase.useMaintainedTemplate()
         testCase.answer('y')
         folder = fullfile(testCase.root, 'local project tools');
         mkdir(folder)
         copyfile(which('toolingsnapshot'), fullfile(folder, 'toolingsnapshot.m'));
         testCase.applyFixture(PathFixture(folder));
         clear toolingsnapshot
         [returned, destination] = mkproject('Existing', 'maketoolbox', true);
         testCase.verifyTrue(returned.snapshot)
         testCase.verifyStagedNamespace(destination, 'Existing')
      end
   end

   methods (Access = private)
      function useMaintainedTemplate(testCase)
         % Real stamps validate the maintained catalogue and all copied sources.
         repo = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         copyfile(fullfile(repo, 'toolbox'), testCase.templateRoot);
      end

      function restoreEnvironment(testCase)
         % Restore every changed variable, including initially empty values.
         for k = 1:numel(testCase.envNames)
            setenv(testCase.envNames(k), testCase.savedEnv{k});
         end
         clear tbx.internal.replacePackagePrefix input toolingsnapshot
      end

      function answer(testCase, value)
         % Control only the interactive response, keeping adoption code real.
         import matlab.unittest.fixtures.PathFixture
         folder = fullfile(testCase.root, 'input fixture');
         mkdir(folder)
         writelines(["function value = input(varargin)"; ...
            "value = '" + string(value) + "';"; "end"], fullfile(folder, 'input.m'));
         state = warning('off', 'MATLAB:dispatcher:nameConflict');
         testCase.addTeardown(@() warning(state));
         testCase.applyFixture(PathFixture(folder));
         clear input
      end

      function failRewrite(testCase, identifier)
         % Inject the failure at the external helper boundary, not in manager code.
         import matlab.unittest.fixtures.PathFixture
         folder = fullfile(testCase.root, 'failure fixture');
         package = fullfile(folder, '+tbx', '+internal');
         mkdir(package)
         writelines(["function replacePackagePrefix(varargin)"; ...
            "error('" + string(identifier) + "', 'injected rewrite failure')"; ...
            "end"], fullfile(package, 'replacePackagePrefix.m'));
         testCase.applyFixture(PathFixture(folder));
         clear tbx.internal.replacePackagePrefix
      end

      function verifyStagedNamespace(testCase, destination, projectname)
         % Expected package content is specified by the fixture's literal call.
         testCase.verifyTrue(isfolder(fullfile(destination, ...
            'toolbox', ['+' projectname])))
         testCase.verifyFalse(isfolder(fullfile(destination, 'toolbox', '+tbx')))
         returned = fileread(fullfile(destination, 'callseed.m'));
         expected = sprintf(['function value = callseed\n' ...
            'value = %s.seedvalue();\nend\n'], ...
            projectname);
         testCase.verifyEqual(returned, expected)
         testCase.verifyEmpty(dir(fullfile(destination, '*.prj')))
         testCase.verifyFalse(isfolder(fullfile(destination, 'resources')))
         testCase.verifyTrue(isfile(fullfile(destination, ...
            'tooling-provenance.json')))
      end

      function verifyFailedStage(testCase)
         % Locate the sole copied package and check that its original bytes remain.
         files = dir(fullfile(testCase.originalRoot, '**', 'seedvalue.m'));
         testCase.assertEqual(numel(files), 1)
         testCase.verifyTrue(endsWith(string(files.folder), ...
            fullfile('toolbox', '+tbx')))
         destination = fileparts(fileparts(files.folder));
         returned = fileread(fullfile(destination, 'callseed.m'));
         expected = fileread(fullfile(testCase.templateRoot, 'callseed.m'));
         testCase.verifyEqual(returned, expected)
         testCase.verifyFalse(isfolder(fullfile(destination, 'resources')))
      end

      function verifySavedFiles(testCase, folder, saved)
         % Existing files must retain their bytes even when new files are added.
         for k = 1:numel(saved)
            returned = testCase.readBytes(fullfile(folder, saved(k).path));
            expected = saved(k).bytes;
            testCase.verifyEqual(returned, expected)
         end
      end
   end

   methods (Static, Access = private)
      function saved = snapshot(folder, ignored)
         % Record relative names and bytes independently of the production copier.
         arguments
            folder (1, 1) string
            ignored (1, :) string = strings(1, 0)
         end
         files = dir(fullfile(folder, '**', '*'));
         files = files(~[files.isdir]);
         paths = string(fullfile({files.folder}, {files.name}));
         keep = true(size(paths));
         for prefix = ignored
            keep = keep & ~startsWith(paths, prefix + filesep);
         end
         paths = sort(paths(keep));
         saved = repmat(struct('path', "", 'bytes', uint8([])), numel(paths), 1);
         for k = 1:numel(paths)
            saved(k).path = extractAfter(paths(k), strlength(folder) + 1);
            saved(k).bytes = testToolboxSeeding.readBytes(paths(k));
         end
      end

      function bytes = readBytes(filename)
         % Binary reads also preserve MAT files and non-ASCII project metadata.
         file = fopen(filename, 'rb');
         assert(file ~= -1, 'test:missingFile', 'Cannot read %s.', filename)
         cleanup = onCleanup(@() fclose(file));
         bytes = fread(file, Inf, '*uint8');
      end
   end
end
