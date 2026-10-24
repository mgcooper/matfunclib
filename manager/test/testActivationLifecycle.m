classdef testActivationLifecycle < matlab.unittest.TestCase
   %TESTACTIVATIONLIFECYCLE Protect independent working and available projects.

   properties
      Root
      Projects
      SavedPath
      SavedFolder
      SavedValues
   end

   properties (Constant)
      % Redirect registries and restore every setting used by these fixtures.
      EnvNames = {'MATLAB_DIRECTORY_PATH','MATLAB_PROJECT_PATH', ...
         'MATLAB_TOOLBOX_PATH','MATLAB_ACTIVE_PROJECT', ...
         'MATLAB_FUNCTION_PATH', ...
         'MATLAB_ACTIVE_PROJECT_PATH','MATLAB_ACTIVE_PROJECT_DATA_PATH', ...
         'USER_DATA_PATH','OLD_CWD','LIFECYCLE_SHARED'}
   end

   properties (TestParameter)
      % These public spellings must have the same navigation result.
      navigation = {'positional','trailing','namevalue'}
      releaseOrder = {'Bfirst','Cfirst'}
      rollbackEnvironment = {'sharedWithB','Aonly','preEditedA'}
      bootstrapLoss = {'wholeTree','leafOnly'}
   end

   methods (TestClassSetup)
      function addSource(testCase)
         % Resolve the tested public entry points from this source copy.
         repo = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
            repo, 'IncludingSubfolders', true));
      end
   end

   methods (TestMethodSetup)
      function makeWorld(testCase)
         % Each case owns its registry, graph, folders and temporary effects.
         testCase.SavedPath = path;
         testCase.SavedFolder = pwd;
         testCase.SavedValues = cellfun(@getenv, testCase.EnvNames, ...
            'UniformOutput', false);
         fixture = testCase.applyFixture( ...
            matlab.unittest.fixtures.TemporaryFolderFixture);
         testCase.addTeardown(@() testCase.restoreWorld());
         testCase.Root = fixture.Folder;
         testCase.Projects = fullfile(fixture.Folder, 'projects');
         mkdir(testCase.Projects);
         names = {'default';'A';'B';'C';'D'};
         folders = cell(size(names));
         for n = 1:numel(names)
            folders{n} = fullfile(testCase.Projects, names{n});
            mkdir(folders{n});
         end
         toolbox = fullfile(fixture.Folder, 'toolboxes', 'tbfix');
         mkdir(toolbox);
         setenv('MATLAB_DIRECTORY_PATH', fixture.Folder);
         setenv('MATLAB_PROJECT_PATH', testCase.Projects);
         setenv('MATLAB_TOOLBOX_PATH', fileparts(toolbox));
         setenv('USER_DATA_PATH', 'working-A-raw-data');
         setenv('OLD_CWD', 'unchanged-navigation-marker');
         setenv('LIFECYCLE_SHARED', 'before-activation');
         projects = table(names, folders, repmat({{}}, numel(names), 1), ...
            [true;false(4,1)], folders, VariableNames={'name','folder', ...
            'activefiles','activeproject','activefolder'});
         writeprjdirectory(projects);
         toolboxes = table({'tbfix'}, {toolbox}, false, "", ...
            VariableNames={'name','source','active','library'});
         writetbdirectory(toolboxes);
         clear depledger
         testCase.writeProject('B', ["[dependencies]"; ...
            "projects = [""D""]"]);
         testCase.writeProject('C', ["[dependencies]"; ...
            "projects = [""D""]"]);
         workon('A', 'updatefiles', false);
      end
   end

   methods (Test)
      function gotoFormsPreserveWorkingSelection(testCase, navigation)
         % A navigation request changes cwd only after successful activation.
         expectedFolder = fullfile(testCase.Projects, 'B');
         originalFolder = pwd;
         expectedState = testCase.workingState();
         switch navigation
            case 'positional'
               activate('B', 'goto', 'asproject', true, 'silent', true);
            case 'trailing'
               activate('B', 'asproject', true, 'silent', true, 'goto');
            case 'namevalue'
               activate('B', 'asproject', true, 'goto', true, 'silent', true);
         end
         testCase.verifyEqual(pwd, expectedFolder);
         testCase.verifyEqual(getenv('OLD_CWD'), originalFolder);
         testCase.verifyEqual(testCase.workingState(), expectedState);
      end

      function falseGotoAndConflictAreSafe(testCase)
         % A conflicting navigation request cannot partially activate a target.
         expectedFolder = pwd;
         activate('B', 'asproject', true, 'goto', false, 'silent', true);
         testCase.verifyEqual(pwd, expectedFolder);
         expectedPath = path;
         testCase.verifyError(@() activate('C', 'goto', ...
            'asproject', true, 'goto', false, 'silent', true), ...
            'matfunclib:activate:conflictingGoto');
         testCase.verifyEqual(path, expectedPath);
         testCase.verifyEqual(pwd, expectedFolder);
      end

      function sharedDependencySurvivesEitherRelease(testCase, releaseOrder)
         % Releasing one root must preserve another root's declared dependency.
         expectedState = testCase.workingState();
         activate('B', 'asproject', true, 'silent', true);
         activate('C', 'asproject', true, 'silent', true);
         testCase.verifyTrue(testCase.onPath('D'));
         if strcmp(releaseOrder, 'Bfirst')
            first = 'B'; second = 'C';
         else
            first = 'C'; second = 'B';
         end
         deactivate(first, 'asproject', true);
         testCase.verifyTrue(testCase.onPath('D'));
         testCase.verifyTrue(testCase.onPath(second));
         deactivate(second, 'asproject', true);
         testCase.verifyFalse(testCase.onPath('D'));
         testCase.verifyEqual(testCase.workingState(), expectedState);
      end

      function laterDirectDependencyOwnerSurvives(testCase)
         % A manual adoption after dependency entry is an independent reason.
         activate('B', 'asproject', true, 'silent', true);
         activate('D', 'asproject', true, 'silent', true);
         activate('D', 'asproject', true, 'silent', true);
         deactivate('B', 'asproject', true);
         testCase.verifyTrue(testCase.onPath('D'));
         deactivate('D', 'asproject', true);
         testCase.verifyFalse(testCase.onPath('D'));
      end

      function preExistingProjectPathIsNotRemovable(testCase)
         % Session ownership cannot claim an earlier user contribution.
         folder = fullfile(testCase.Projects, 'B');
         addpath(folder, '-end');
         expected = strsplit(path, pathsep);
         activate('B', 'asproject', true, 'silent', true);
         unrelated = fullfile(testCase.Root, 'unrelated');
         mkdir(unrelated);
         addpath(unrelated, '-begin');
         deactivate('B', 'asproject', true);
         returned = strsplit(path, pathsep);
         testCase.verifyTrue(any(strcmp(returned, folder)));
         testCase.verifyTrue(any(strcmp(returned, unrelated)));
         testCase.verifyEqual(returned(ismember(returned, expected)), expected);
      end

      function workingAndDirectOwnershipAreIndependent(testCase)
         % Workoff releases the working reason while an explicit owner remains.
         activate('A', 'asproject', true, 'silent', true);
         workoff('A', 'updatefiles', false);
         testCase.verifyTrue(testCase.onPath('A'));
         deactivate('A', 'asproject', true);
         testCase.verifyFalse(testCase.onPath('A'));
      end

      function declaredConflictPrecedesMutation(testCase)
         % Literal declarations allow equal sharing and reject incompatible use.
         testCase.writeProject('B', ["[activation.environment]"; ...
            "LIFECYCLE_SHARED = ""B-and-C"""]);
         testCase.writeProject('C', ["[activation.environment]"; ...
            "LIFECYCLE_SHARED = ""different"""]);
         activate('B', 'asproject', true, 'silent', true);
         testCase.verifyEqual(getenv('LIFECYCLE_SHARED'), 'B-and-C');
         expectedPath = path;
         expectedState = testCase.workingState();
         testCase.verifyError(@() activate('C', 'asproject', true, ...
            'silent', true), 'matfunclib:depledger:environmentConflict');
         testCase.verifyEqual(path, expectedPath);
         testCase.verifyEqual(testCase.workingState(), expectedState);
         testCase.verifyEqual(getenv('LIFECYCLE_SHARED'), 'B-and-C');
         deactivate('B', 'asproject', true);
         testCase.verifyEqual(getenv('LIFECYCLE_SHARED'), 'before-activation');
      end

      function invalidNextWorkingGraphKeepsA(testCase)
         % Validation must finish before the prior working context is released.
         testCase.writeProject('B', ["[dependencies]"; ...
            "projects = [""not-registered""]"]);
         expectedState = testCase.workingState();
         expectedPath = path;
         expectedFolder = pwd;
         testCase.verifyError(@() workon('B', 'updatefiles', false), ...
            'matfunclib:resolveprojectdeps:unknownProject');
         testCase.verifyEqual(testCase.workingState(), expectedState);
         testCase.verifyEqual(path, expectedPath);
         testCase.verifyEqual(pwd, expectedFolder);
      end

      function equalEnvironmentOwnersShareAndPreserveUserChanges(testCase)
         % Equal literal declarations share one prior value until the last exit.
         declaration = ["[activation.environment]"; ...
            "LIFECYCLE_SHARED = ""shared-value"""];
         testCase.writeProject('B', declaration);
         testCase.writeProject('C', declaration);
         activate('B', 'asproject', true, 'silent', true);
         activate('C', 'asproject', true, 'silent', true);
         deactivate('B', 'asproject', true);
         testCase.verifyEqual(getenv('LIFECYCLE_SHARED'), 'shared-value');
         setenv('LIFECYCLE_SHARED', 'intervening-user-value');
         testCase.verifyWarning(@() deactivate('C', 'asproject', true), ...
            'matfunclib:depledger:environmentChanged');
         testCase.verifyEqual(getenv('LIFECYCLE_SHARED'), 'intervening-user-value');
      end

      function setupSelectionIsCachedAndMissingPathsRepair(testCase)
         % The file counter instruments invocation only inside this owned fixture.
         root = fullfile(testCase.Projects, 'B');
         mkdir(fullfile(root, 'code'));
         mkdir(fullfile(root, 'unselected'));
         writelines(["function setup(varargin)"; ...
            "root = fileparts(mfilename('fullpath'));"; ...
            "counter = fullfile(root, 'counter.mat');"; ...
            "count = 0; if isfile(counter), load(counter, 'count'); end"; ...
            "count = count + 1; save(counter, 'count');"; ...
            "addpath(root); addpath(fullfile(root, 'code'));"; "end"], ...
            fullfile(root, 'setup.m'));
         activate('B', 'asproject', true, 'silent', true);
         expected = 1;
         returned = load(fullfile(root, 'counter.mat'), 'count');
         testCase.verifyEqual(returned.count, expected);
         testCase.verifyFalse(any(strcmp(strsplit(path, pathsep), ...
            fullfile(root, 'unselected'))));
         rmpath(fullfile(root, 'code'));
         activate('B', 'asproject', true, 'silent', true);
         testCase.verifyTrue(any(strcmp(strsplit(path, pathsep), ...
            fullfile(root, 'code'))));
         workon('B', 'updatefiles', false);
         workon('B', 'updatefiles', false);
         returned = load(fullfile(root, 'counter.mat'), 'count');
         testCase.verifyEqual(returned.count, expected);
         activate('B', 'asproject', true, 'except', {'code'}, 'silent', true);
         testCase.verifyTrue(any(strcmp(strsplit(path, pathsep), ...
            fullfile(root, 'code'))));
         workoff('B', 'updatefiles', false);
         testCase.verifyFalse(any(strcmp(strsplit(path, pathsep), ...
            fullfile(root, 'code'))));
         testCase.verifyTrue(testCase.onPath('B'));
      end

      function workingHookFailureRestoresManagerContext(testCase)
         % An attempted working hook fails visibly after B obtains availability.
         workoff('A', 'updatefiles', false);
         testCase.writeProject('A', ["[activation.environment]"; ...
            "LIFECYCLE_SHARED = ""working-A-value"""]);
         testCase.writeProject('B', ["[dependencies]"; "projects = [""D""]"; ...
            "[activation.environment]"; "LIFECYCLE_SHARED = ""working-B-value"""]);
         workon('A', 'updatefiles', false);
         root = fullfile(testCase.Projects, 'B');
         writelines(["function Config(varargin)"; ...
            "error('fixture:working:failed', 'Deliberate working-hook failure.');"; ...
            "end"], fullfile(root, 'Config.m'));
         expected = testCase.workingState();
         expectedFolder = pwd;
         warningState = warning('off', 'fixture:working:failed');
         cleanup = onCleanup(@() warning(warningState));
         testCase.verifyError(@() workon('B', 'updatefiles', false), ...
            'matfunclib:workon:configurationFailed');
         testCase.verifyEqual(testCase.workingState(), expected);
         testCase.verifyEqual(pwd, expectedFolder);
         testCase.verifyTrue(testCase.onPath('A'));
         testCase.verifyFalse(testCase.onPath('B'));
         testCase.verifyFalse(testCase.onPath('D'));
         testCase.verifyEqual(getenv('LIFECYCLE_SHARED'), 'working-A-value');
         clear cleanup
      end

      function failedWorkingEntryPreservesEnvironmentEdits(testCase, rollbackEnvironment)
         % Failed hooks and pre-entry user edits are outside manager rollback.
         workoff('A', 'updatefiles', false);
         testCase.writeProject('A', ["[activation.environment]"; ...
            "LIFECYCLE_SHARED = ""working-A-value"""]);
         if strcmp(rollbackEnvironment, 'Aonly')
            testCase.writeProject('B', ["[dependencies]"; "projects = [""D""]"]);
         else
            testCase.writeProject('B', ["[dependencies]"; "projects = [""D""]"; ...
               "[activation.environment]"; "LIFECYCLE_SHARED = ""working-B-value"""]);
         end
         workon('A', 'updatefiles', false);
         if strcmp(rollbackEnvironment, 'preEditedA')
            expected = 'user-before-transition';
            setenv('LIFECYCLE_SHARED', expected);
            hookEdit = strings(0, 1);
         else
            expected = 'failed-hook-value';
            hookEdit = "setenv('LIFECYCLE_SHARED', 'failed-hook-value');";
         end
         root = fullfile(testCase.Projects, 'B');
         writelines(["function Config(varargin)"; hookEdit; ...
            "error('fixture:working:failed', 'Deliberate working-hook failure.');"; ...
            "end"], fullfile(root, 'Config.m'));
         expectedState = testCase.workingState();
         expectedFolder = pwd;
         warningState = warning('off', 'fixture:working:failed');
         cleanup = onCleanup(@() warning(warningState));
         testCase.verifyError(@() workon('B', 'updatefiles', false), ...
            'matfunclib:workon:configurationFailed');
         returned = getenv('LIFECYCLE_SHARED');
         testCase.verifyEqual(returned, expected);
         testCase.verifyEqual(testCase.workingState(), expectedState);
         testCase.verifyEqual(pwd, expectedFolder);
         testCase.verifyTrue(testCase.onPath('A'));
         testCase.verifyFalse(testCase.onPath('B'));
         testCase.verifyFalse(testCase.onPath('D'));
         testCase.verifyWarning(@() workoff('A', 'updatefiles', false), ...
            'matfunclib:depledger:environmentChanged');
         returned = getenv('LIFECYCLE_SHARED');
         testCase.verifyEqual(returned, expected);
         clear cleanup
      end

      function bootstrapRepairRetainsTheOwnersRequestedPrecedence(testCase)
         % Literal competing implementations expose an append-only bootstrap
         % that repairs files but loses the still-live owner's checkout priority.
         logic = fileparts(which('isscalartext'));
         systemlib = fileparts(which('withcd'));
         library = fullfile(testCase.Root, 'function-library');
         addon = fullfile(testCase.Root, 'old-library');
         mkdir(library);
         mkdir(addon);
         copyfile(logic, fullfile(library, 'liblogic'));
         copyfile(systemlib, fullfile(library, 'libsys'));
         writelines(["function value = lifecycle_library_marker"; ...
            "%LIFECYCLE_LIBRARY_MARKER Selected checkout literal."; ...
            "value = 17;"; "end"], fullfile(library, 'lifecycle_library_marker.m'));
         writelines(["function value = lifecycle_library_marker"; ...
            "%LIFECYCLE_LIBRARY_MARKER Older installed literal."; ...
            "value = 29;"; "end"], fullfile(addon, 'lifecycle_library_marker.m'));
         projects = readprjdirectory();
         index = getprjidx('D', projects);
         projects.folder(index) = {library};
         projects.activefolder(index) = {library};
         writeprjdirectory(projects);
         addpath(addon, '-begin');
         testCase.verifyEqual(lifecycle_library_marker(), 29);
         activate('D', 'asproject', true, 'silent', true);
         testCase.verifyEqual(lifecycle_library_marker(), 17);
         rmpath(genpath(library));
         rmpath(genpath(logic));
         rmpath(genpath(systemlib));
         setenv('MATLAB_FUNCTION_PATH', library);
         activate('D', 'asproject', true, 'silent', true);
         testCase.verifyEqual(lifecycle_library_marker(), 17);
         testCase.verifyEqual(which('lifecycle_library_marker'), ...
            fullfile(library, 'lifecycle_library_marker.m'));
         testCase.verifyEqual(getenv('MATLAB_ACTIVE_PROJECT'), 'A');
      end

      function bootstrapRepairsTheConfiguredCheckoutWithOtherHelpersPresent(testCase, bootstrapLoss)
         % Surviving helper names cannot prove that every configured folder remains.
         logic = fileparts(which('isscalartext'));
         systemlib = fileparts(which('withcd'));
         configured = fullfile(testCase.Root, 'configured-library');
         older = fullfile(testCase.Root, 'older-library');
         mkdir(configured);
         mkdir(older);
         leaf = fullfile(configured, 'leaf');
         mkdir(leaf);
         copyfile(logic, fullfile(configured, 'liblogic'));
         copyfile(systemlib, fullfile(configured, 'libsys'));
         copyfile(logic, fullfile(older, 'liblogic'));
         copyfile(systemlib, fullfile(older, 'libsys'));
         addpath(genpath(older), '-begin');
         addpath(genpath(configured), '-begin');
         if strcmp(bootstrapLoss, 'wholeTree')
            rmpath(genpath(configured));
            helperRoot = older;
         else
            rmpath(leaf);
            helperRoot = configured;
         end
         setenv('MATLAB_FUNCTION_PATH', configured);
         testCase.verifyEqual(which('isscalartext'), ...
            fullfile(helperRoot, 'liblogic', 'isscalartext.m'));
         testCase.verifyEqual(which('withcd'), ...
            fullfile(helperRoot, 'libsys', 'withcd.m'));
         expectedState = testCase.workingState();
         activate('B', 'asproject', true, 'silent', true);
         returned = ismember({fullfile(configured, 'liblogic'), ...
            fullfile(configured, 'libsys'), leaf}, strsplit(path, pathsep));
         expected = [true true true];
         testCase.verifyEqual(returned, expected);
         testCase.verifyEqual(testCase.workingState(), expectedState);
      end

      function safeSetupCanUseItsDeclaredDependency(testCase)
         % A dependent Setup must see the selected dependency and its declaration.
         dependency = fullfile(testCase.Projects, 'D');
         older = fullfile(testCase.Root, 'older-dependency');
         root = fullfile(testCase.Projects, 'B');
         selected = fullfile(root, 'selected');
         mkdir(older);
         mkdir(selected);
         writelines(["function value = lifecycle_dependency_marker"; ...
            "%LIFECYCLE_DEPENDENCY_MARKER Selected dependency literal."; ...
            "value = 17;"; "end"], fullfile(dependency, 'lifecycle_dependency_marker.m'));
         writelines(["function value = lifecycle_dependency_marker"; ...
            "%LIFECYCLE_DEPENDENCY_MARKER Older dependency literal."; ...
            "value = 29;"; "end"], fullfile(older, 'lifecycle_dependency_marker.m'));
         testCase.writeProject('D', ["[activation.environment]"; ...
            "LIFECYCLE_SHARED = ""declared-D-value"""]);
         writelines(["function Setup(varargin)"; ...
            "%SETUP Select paths after the declared dependency is available."; ...
            "assert(lifecycle_dependency_marker() == 17);"; ...
            "assert(strcmp(getenv('LIFECYCLE_SHARED'), 'declared-D-value'));"; ...
            "addpath(fullfile(fileparts(mfilename('fullpath')), 'selected'));"; ...
            "end"], fullfile(root, 'Setup.m'));
         addpath(older, '-begin');
         returned = lifecycle_dependency_marker();
         expected = 29;
         testCase.verifyEqual(returned, expected);
         activate('B', 'asproject', true, 'silent', true);
         returned = lifecycle_dependency_marker();
         expected = 17;
         testCase.verifyEqual(returned, expected);
         testCase.verifyTrue(any(strcmp(strsplit(path, pathsep), selected)));
         deactivate('B', 'asproject', true);
         returned = lifecycle_dependency_marker();
         expected = 29;
         testCase.verifyEqual(returned, expected);
         testCase.verifyEqual(getenv('LIFECYCLE_SHARED'), 'before-activation');
      end

      function failingSafeSetupCannotClaimSuccessfulAvailability(testCase)
         % Legacy setup mutation is guarded; failure releases this new entry.
         toolboxes = readtbdirectory(gettbdirectorypath());
         extra = toolboxes(1, :);
         extra.name = {'tbfix2'};
         extra.source = {fullfile(testCase.Root, 'second-toolbox')};
         mkdir(extra.source{1});
         writetbdirectory([toolboxes; extra]);
         testCase.writeProject('B', ["[dependencies]"; ...
            "projects = [""D""]"; "toolboxes = [""tbfix"", ""tbfix2""]"]);
         root = fullfile(testCase.Projects, 'B');
         writelines(["function setup(varargin)"; ...
            "%SETUP Deliberately failing owned regression fixture."; ...
            "setenv('MATLAB_ACTIVE_PROJECT', 'bad-setup-selection');"; ...
            "error('fixture:safeSetup:failed', 'Deliberate setup failure.');"; ...
            "end"], fullfile(root, 'setup.m'));
         expected = testCase.workingState();
         expectedPath = path;
         warningState = warning('off', 'fixture:safeSetup:failed');
         cleanup = onCleanup(@() warning(warningState));
         testCase.verifyError(@() activate('B', 'asproject', true, ...
            'silent', true), 'matfunclib:activate:setupFailed');
         testCase.verifyEqual(testCase.workingState(), expected);
         testCase.verifyEqual(path, expectedPath);
         testCase.verifyFalse(testCase.onPath('B'));
         testCase.verifyFalse(testCase.onPath('D'));
         toolboxes = readtbdirectory(gettbdirectorypath());
         returned = logical(toolboxes.active(:)');
         expected = [false false];
         testCase.verifyEqual(returned, expected);
         clear cleanup
      end

      function completionUsesRegistriesAndDeduplicatesNames(testCase)
         % Completion must include registered names even outside the project tree.
         outside = fullfile(testCase.Root, 'outside-project-tree');
         mkdir(outside);
         projects = readprjdirectory();
         alias = projects(1, :);
         alias.name = {'tbfix'};
         alias.folder = {outside};
         alias.activefolder = {outside};
         alias.activeproject = false;
         writeprjdirectory([projects; alias]);
         returned = getactivationnames();
         testCase.verifyTrue(all(ismember({'A'; 'B'; 'tbfix'}, returned)));
         testCase.verifyEqual(numel(unique(lower(string(returned)))), numel(returned));
         testCase.verifyEqual(sum(strcmp(returned, 'tbfix')), 1);
         activate('tbfix', 'asproject', true, 'silent', true);
         testCase.verifyTrue(any(strcmp(strsplit(path, pathsep), outside)));
         activate('tbfix', 'silent', true);
         deactivate('tbfix');
         testCase.verifyTrue(any(strcmp(strsplit(path, pathsep), outside)));
         deactivate('tbfix', 'asproject', true);
         testCase.verifyFalse(any(strcmp(strsplit(path, pathsep), outside)));
      end

      function workingEnvironmentReplacementIsTransactional(testCase)
         % Switching work replaces A's working reason, not an independent owner.
         workoff('A', 'updatefiles', false);
         testCase.writeProject('A', ["[activation.environment]"; ...
            "LIFECYCLE_SHARED = ""working-A-value"""]);
         testCase.writeProject('B', ["[activation.environment]"; ...
            "LIFECYCLE_SHARED = ""working-B-value"""]);
         workon('A', 'updatefiles', false);
         workon('B', 'updatefiles', false);
         testCase.verifyEqual(getenv('LIFECYCLE_SHARED'), 'working-B-value');
         testCase.verifyEqual(getactiveproject(), 'B');
         workoff('B', 'updatefiles', false);
         testCase.verifyEqual(getenv('LIFECYCLE_SHARED'), 'before-activation');
      end

      function workingSwitchRespectsAnIndependentConflictingOwner(testCase)
         % A direct reason survives workoff and must block incompatible B entry.
         workoff('A', 'updatefiles', false);
         testCase.writeProject('A', ["[activation.environment]"; ...
            "LIFECYCLE_SHARED = ""working-A-value"""]);
         testCase.writeProject('B', ["[activation.environment]"; ...
            "LIFECYCLE_SHARED = ""working-B-value"""]);
         workon('A', 'updatefiles', false);
         activate('A', 'asproject', true, 'silent', true);
         expected = testCase.workingState();
         testCase.verifyError(@() workon('B', 'updatefiles', false), ...
            'matfunclib:depledger:environmentConflict');
         testCase.verifyEqual(getenv('LIFECYCLE_SHARED'), 'working-A-value');
         testCase.verifyEqual(testCase.workingState(), expected);
      end

      function interveningPathMoveIsPreserved(testCase)
         % Moving a managed folder across old peers is a user edit, not removal.
         activate('B', 'asproject', true, 'silent', true);
         addpath(fullfile(testCase.Projects, 'B'), '-end');
         testCase.verifyWarning(@() deactivate('B', 'asproject', true), ...
            'matfunclib:depledger:pathChanged');
         testCase.verifyTrue(testCase.onPath('B'));
         testCase.verifyFalse(testCase.onPath('D'));
      end

      function gotoInsideAnOrdinaryValueStaysLiteral(testCase)
         % The exclusion value is not another navigation request.
         mkdir(fullfile(testCase.Projects, 'B', 'goto'));
         expected = pwd;
         activate('B', 'asproject', true, 'except', 'goto', ...
            'goto', false, 'silent', true);
         testCase.verifyEqual(pwd, expected);
         testCase.verifyFalse(any(strcmp(strsplit(path, pathsep), ...
            fullfile(testCase.Projects, 'B', 'goto'))));
      end

      function defaultDiscoverySkipsHiddenDescendantsNotDottedNames(testCase)
         % Discovery must not expose repository internals or reject ordinary dots.
         root = fullfile(testCase.Projects, 'B');
         names = {'code', 'version.1', '.hidden', 'CVS'};
         for k = 1:numel(names)
            mkdir(fullfile(root, names{k}));
         end
         activate('B', 'asproject', true, 'silent', true);
         entries = strsplit(path, pathsep);
         returned = cellfun(@(name) any(strcmp(entries, fullfile(root, name))), names);
         expected = [true true false false];
         testCase.verifyEqual(returned, expected);
      end

      function missingSiblingRecoveryFailsVisibly(testCase)
         % Kernel commands remain available while their required sibling is lost.
         logic = fileparts(which('isscalartext'));
         systemlib = fileparts(which('withcd'));
         rmpath(logic, systemlib);
         testCase.verifyEmpty(which('isscalartext'));
         setenv('MATLAB_FUNCTION_PATH', fullfile(testCase.Root, 'missing-sibling'));
         expected = path;
         testCase.verifyError(@() activate('B', 'asproject', true, ...
            'silent', true), 'matfunclib:manager:mconfig:missingFunctionPath');
         testCase.verifyEqual(path, expected);
         testCase.verifyEqual(getenv('MATLAB_ACTIVE_PROJECT'), 'A');
      end

      function aliasesShareResourceAndRetainSeparateReasons(testCase)
         % A physical checkout has one identity even through two registrations.
         testCase.assumeFalse(ispc, 'This fixture uses POSIX directory symlinks.');
         root = fullfile(testCase.Projects, 'B');
         alias = fullfile(testCase.Root, 'linked-B');
         command = sprintf('ln -s ''%s'' ''%s''', root, alias);
         returned = system(command);
         testCase.assertEqual(returned, 0);
         projects = readprjdirectory();
         index = getprjidx('C', projects);
         projects.folder(index) = {alias};
         projects.activefolder(index) = {alias};
         writeprjdirectory(projects);
         activate('B', 'asproject', true, 'silent', true);
         activate('C', 'asproject', true, 'silent', true);
         snapshot = depledger('snapshot', 'fixture');
         left = snapshot.owners(strcmp({snapshot.owners.id}, 'direct:project:b'));
         right = snapshot.owners(strcmp({snapshot.owners.id}, 'direct:project:c'));
         testCase.verifyEqual(left.nodes(end).key, right.nodes(end).key);
         deactivate('B', 'asproject', true);
         testCase.verifyTrue(testCase.onPath('B'));
         deactivate('C', 'asproject', true);
         testCase.verifyFalse(testCase.onPath('B'));
         testCase.verifyFalse(testCase.onPath('D'));
      end
   end

   methods (Access = private)
      function state = workingState(~)
         % Independent literal keys describe the accepted working context.
         state = {getactiveproject(), getenv('MATLAB_ACTIVE_PROJECT'), ...
            getenv('MATLAB_ACTIVE_PROJECT_PATH'), ...
            getenv('MATLAB_ACTIVE_PROJECT_DATA_PATH'), getenv('USER_DATA_PATH')};
      end

      function returned = onPath(testCase, name)
         % Match complete entries rather than matching a sibling prefix.
         expected = fullfile(testCase.Projects, name);
         returned = any(strcmp(strsplit(path, pathsep), expected));
      end

      function writeProject(testCase, name, text)
         % Tiny declarations supply the test graph without production data.
         writelines(text, fullfile(testCase.Projects, name, 'mproject.toml'));
      end

      function restoreWorld(testCase)
         % Restore state before the fixture deletes a current or owned folder.
         cd(testCase.SavedFolder);
         path(testCase.SavedPath);
         for n = 1:numel(testCase.EnvNames)
            setenv(testCase.EnvNames{n}, testCase.SavedValues{n});
         end
         clear depledger
      end
   end
end
