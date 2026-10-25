classdef testTemplateSharedHelpers < matlab.unittest.TestCase
   %TESTTEMPLATESHAREDHELPERS Exercise portable template helper contracts.
   % PreparedRoot lets a coverage runner register exact copied files before
   % test setup. Standalone runs prepare their own copies.

   properties (ClassSetupParameter)
      PreparedRoot = {''}
   end

   properties (TestParameter)
      Existing = {false, true}
      PartialWrite = {false, true}
   end

   properties (Access = private)
      Root
      Data
   end

   methods (TestClassSetup)
      function prepareTemplate(testCase, PreparedRoot)
         % Standalone tests own their copies; coverage can supply known copies.
         import matlab.unittest.fixtures.PathFixture
         import matlab.unittest.fixtures.TemporaryFolderFixture
         if isempty(PreparedRoot)
            fixture = testCase.applyFixture(TemporaryFolderFixture);
            testCase.Root = fixture.Folder;
            template = fileparts(fileparts(mfilename('fullpath')));
            testTemplateSharedHelpers.prepareFixtures(template, testCase.Root);
         else
            testCase.Root = char(PreparedRoot);
         end
         names = {'normal', 'legacy', 'missing', 'rollback', 'zipinterleave'};
         for k = 1:numel(names)
            testCase.applyFixture(PathFixture(fullfile( ...
               testCase.Root, names{k}, 'toolbox')));
         end
      end
   end

   methods (TestMethodSetup)
      function prepareData(testCase)
         % Data is separate from the fixed, instrumented source copies.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         testCase.Data = fixture.Folder;
      end
   end

   methods (Test)
      function backupNamesAndFileCopy(testCase)
         % A backup must retain bytes and return a consistent path and name.
         backup = tbx.internal.privatefunction('backupfile');
         source = fullfile(testCase.Data, 'sample.txt');
         expected = 'unchanged payload';
         writelines(expected, source);
         sourceBytes = fileread(source);
         [returnedPath, returnedName] = backup(source, true);
         testCase.verifyEqual(fileread(returnedPath), sourceBytes)
         testCase.verifyEqual(returnedPath, ...
            fullfile(testCase.Data, returnedName))
         testCase.verifyEqual(fileread(source), sourceBytes)

         % Name-only and no-output calls must not create another file or ans.
         before = string({dir(testCase.Data).name});
         returned = evalc('backup(source);');
         expected = '';
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(string({dir(testCase.Data).name}), before)
      end

      function backupZipPreservesFileAndFolder(testCase)
         % Both source kinds retain their originals after archive creation.
         backup = tbx.internal.privatefunction('backupfile');
         sources = {fullfile(testCase.Data, 'single.txt'), ...
            fullfile(testCase.Data, 'folder')};
         mkdir(sources{2})
         payloads = {sources{1}, fullfile(sources{2}, 'payload.txt')};
         expected = 'archive payload';
         for k = 1:numel(payloads)
            writelines(expected, payloads{k});
         end
         expectedBytes = fileread(payloads{1});
         for k = 1:numel(sources)
            returned = backup(sources{k}, true, true);
            testCase.verifyTrue(isfile(returned))
            testCase.verifyFalse(isfile(erase(returned, '.zip')))
            testCase.verifyFalse(isfolder(erase(returned, '.zip')))
            destination = fullfile(testCase.Data, ['unpacked' num2str(k)]);
            mkdir(destination)
            files = unzip(returned, destination);
            files = files(cellfun(@isfile, files));
            testCase.verifyNumElements(files, 1)
            testCase.verifyEqual(fileread(files{1}), expectedBytes)
            testCase.verifyEqual(fileread(payloads{k}), expectedBytes)
         end
      end

      function backupCollisionPreservesExistingBytes(testCase)
         % Match an observed timestamp rather than replace the real clock.
         backup = tbx.internal.privatefunction('backupfile');
         source = fullfile(testCase.Data, 'collision.txt');
         writelines('source payload', source);
         [oldMessage, oldIdentifier] = lastwarn;
         restore = onCleanup(@() lastwarn(oldMessage, oldIdentifier));
         matched = false;
         for attempt = 1:5
            proposed = backup(source);
            writelines('existing backup payload', proposed);
            expected = fileread(proposed);
            lastwarn('');
            returned = backup(source, true);
            if strcmp(returned, proposed)
               matched = true;
               message = lastwarn;
               testCase.verifySubstring(message, 'Backup already exists:')
               testCase.verifyEqual(fileread(proposed), expected)
               break
            end
         end
         testCase.assertTrue(matched, ...
            'The fixture could not construct a same-timestamp collision.')
         clear restore
      end

      function backupZipToleratesRemovedIntermediate(testCase)
         % Real ZIP completes before the fixture removes only its input copy.
         backup = fixtureZip.internal.privatefunction('backupfile');
         source = fullfile(testCase.Root, 'zip-data', 'payload.txt');
         expected = sprintf('archive survives interleaving\n');
         testTemplateSharedHelpers.writeText(source, expected);
         returned = backup(source, true, true);
         testCase.verifyTrue(isfile(returned))
         testCase.verifyFalse(isfile(erase(returned, '.zip')))
         destination = fullfile(testCase.Data, 'unpacked');
         mkdir(destination)
         files = unzip(returned, destination);
         files = files(cellfun(@isfile, files));
         testCase.assertNumElements(files, 1)
         testCase.verifyEqual(fileread(files{1}), expected)
         testCase.verifyEqual(fileread(source), expected)
      end

      function backupMissingSourceWarnsWithoutCreatingData(testCase)
         % The documented missing-source path still returns its proposed name.
         backup = tbx.internal.privatefunction('backupfile');
         [oldMessage, oldIdentifier] = lastwarn;
         restore = onCleanup(@() lastwarn(oldMessage, oldIdentifier));
         lastwarn('');
         source = fullfile(testCase.Data, 'absent.txt');
         returned = backup(source, true);
         [message, identifier] = lastwarn;
         expectedIdentifier = '';
         testCase.verifySubstring(message, 'No backup made. File not found:')
         testCase.verifyEqual(identifier, expectedIdentifier)
         testCase.verifyFalse(isfile(returned))
         testCase.verifyFalse(isfolder(returned))
         clear restore
      end

      function backupLegacyPredicateUsesRealCopy(testCase)
         % This selects the legacy branch on MATLAB; it is not old-release proof.
         backup = fixtureLegacy.internal.privatefunction('backupfile');
         source = fullfile(testCase.Data, 'legacy');
         mkdir(source)
         writelines('legacy payload', fullfile(source, 'payload.txt'));
         expected = fileread(fullfile(source, 'payload.txt'));
         returned = backup(string([source filesep]), true);
         testCase.verifyEqual(fileread(fullfile(returned, 'payload.txt')), expected)
         testCase.verifyEqual(fileread(fullfile(source, 'payload.txt')), expected)
      end

      function listfilesReturnsLiteralRosters(testCase)
         % The expected names come from the fixture, not the filtering code.
         list = tbx.internal.privatefunction('listfiles');
         second = fullfile(testCase.Data, 'second');
         mkdir(second)
         names = {'alpha.m', 'beta.mat', 'notes.txt', '.hidden.m'};
         for k = 1:numel(names)
            writelines('fixture data', fullfile(testCase.Data, names{k}));
         end
         writelines('fixture data', fullfile(second, 'gamma.m'));
         [returned, count] = list(testCase.Data, 'aslist', true, 'mfiles', true);
         expected = {'alpha.m'};
         expectedCount = 1;
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(count, expectedCount)

         % Combined formats and multi-folder outputs protect the public options.
         returned = list(testCase.Data, 'aslist', true, 'asstring', true, ...
            'mfiles', true, 'matfiles', true);
         expected = ["alpha.m"; "beta.mat"];
         testCase.verifyEqual(returned, expected)
         returned = list([string(testCase.Data); string(second)], 'mfiles', true);
         expected = ["alpha.m"; "gamma.m"];
         testCase.verifyEqual(string({returned.name}).', expected)
         returned = list([string(testCase.Data); string(second)], ...
            'asstruct', false, 'mfiles', true);
         returned = vertcat(returned{:});
         testCase.verifyEqual(string({returned.name}).', expected)

         % Pattern normalization and recursion must still select literal data.
         returned = list(testCase.Data, 'aslist', true, 'pattern', '.txt');
         expected = {'notes.txt'};
         testCase.verifyEqual(returned, expected)
         returned = list(testCase.Data, 'aslist', true, 'pattern', '*notes*');
         testCase.verifyEqual(returned, expected)
         returned = list(testCase.Data, 'aslist', true, 'subfolders', true, ...
            'mfiles', true, 'fullpath', true);
         expected = sort({fullfile(testCase.Data, 'alpha.m'); ...
            fullfile(second, 'gamma.m')});
         testCase.verifyEqual(sort(returned), expected)
         returned = list(testCase.Data, 'aslist', true, 'subfolders', true, ...
            'pattern', 'gamma');
         expected = {'gamma.m'};
         testCase.verifyEqual(returned, expected)

         % A requested literal pattern excludes only the named fixture file.
         writelines('fixture data', fullfile(testCase.Data, 'discard-token.m'));
         returned = list(testCase.Data, 'aslist', true, 'mfiles', true, ...
            'rmpatterns', 'discard-token');
         expected = {'alpha.m'};
         testCase.verifyEqual(returned, expected)

         % No-output calls must not print or change the directory's contents.
         before = string({dir(testCase.Data).name});
         returned = evalc('list(testCase.Data);');
         expected = '';
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(string({dir(testCase.Data).name}), before)
      end

      function omittedFoldersUseCurrentDirectory(testCase)
         % The no-input defaults must use the caller's current folder.
         list = tbx.internal.privatefunction('listfiles');
         packages = tbx.internal.privatefunction('mpackagefolders');
         original = pwd;
         restore = onCleanup(@() cd(original));
         writelines('fixture data', fullfile(testCase.Data, 'only.txt'));
         mkdir(fullfile(testCase.Data, '+onlypackage'))
         cd(testCase.Data)
         returned = list();
         expected = {'only.txt'};
         testCase.verifyEqual({returned.name}, expected)
         returned = packages();
         expected = {'+onlypackage'};
         testCase.verifyEqual({returned.name}, expected)
         clear restore
      end

      function getcontentsFiltersAndRejectsUnknownOption(testCase)
         % Literal files and directory flags cover each supported filter kind.
         contents = tbx.internal.privatefunction('getcontents');
         mkdir(fullfile(testCase.Data, 'sub'))
         mkdir(fullfile(testCase.Data, '.hidden'))
         writelines('data', fullfile(testCase.Data, 'alpha.m'));
         writelines('data', fullfile(testCase.Data, 'notes.txt'));
         writelines('data', fullfile(testCase.Data, 'sub', 'leaf.txt'));
         [returned, flags] = contents(testCase.Data, 'filter', 'all', 'sort', true);
         expected = {'alpha.m'; 'notes.txt'; 'sub'};
         expectedFlags = [false; false; true];
         testCase.verifyEqual(returned, expected)
         testCase.verifyEqual(flags, expectedFlags)
         returned = contents(testCase.Data);
         testCase.verifyEqual(returned, expected)
         returned = contents([testCase.Data filesep]);
         testCase.verifyEqual(returned, expected)
         returned = contents(testCase.Data, 'filter', '*.m');
         expected = {'alpha.m'};
         testCase.verifyEqual(returned, expected)
         returned = contents([testCase.Data filesep], 'filter', 'leaf', ...
            'path', 'full', 'rec', true);
         expected = {fullfile(testCase.Data, 'sub', 'leaf.txt')};
         testCase.verifyEqual(returned, expected)
         expectedError = 'iosr:getContents:unknownOption';
         testCase.verifyError(@() contents(testCase.Data, 'unknown', true), ...
            expectedError)
      end

      function dotAndPackageFiltersRetainTheirDistinctContracts(testCase)
         % Keep-dot mode removes dot-prefixed names shorter than three characters.
         removeDots = tbx.internal.privatefunction('rmdotfolders');
         input = struct('name', {'.', '..', '.git', '.a', 'plain'});
         returned = removeDots(input);
         expected = {'plain'};
         testCase.verifyEqual({returned.name}, expected)
         returned = removeDots(input, true);
         expected = {'.git', 'plain'};
         testCase.verifyEqual({returned.name}, expected)

         % Empty and nested package roots exercise real what/dir discovery.
         packages = tbx.internal.privatefunction('mpackagefolders');
         message = evalc('returned = packages(testCase.Data);');
         expected = [];
         testCase.verifyEqual(returned, expected)
         testCase.verifySubstring(message, 'no packages')
         mkdir(fullfile(testCase.Data, '+outer', '+inner'))
         returned = packages(testCase.Data, 'aspathlist', true, 'asstring', true);
         expected = sort([string(fullfile(testCase.Data, '+outer')); ...
            string(fullfile(testCase.Data, '+outer', '+inner'))]);
         testCase.verifyEqual(sort(returned(:)), expected)
         returned = packages(testCase.Data, 'aspathlist', true);
         testCase.verifyEqual(sort(string(returned(:))), expected)
         returned = packages(testCase.Data);
         expected = sort(["+outer"; "+inner"]);
         testCase.verifyEqual(sort(string({returned.name}).'), expected)
      end

      function withcdRestoresAndSuppressesMissingOriginal(testCase)
         % Register the outer restoration before a test changes directories.
         change = tbx.internal.privatefunction('withcd');
         original = pwd;
         restore = onCleanup(@() cd(original));
         destination = fullfile(testCase.Data, 'destination');
         vanished = fullfile(testCase.Data, 'vanished');
         mkdir(destination)
         mkdir(vanished)
         guard = change(destination);
         testCase.assertClass(guard, 'onCleanup')
         expected = destination;
         testCase.verifyEqual(pwd, expected)
         clear guard
         expected = original;
         testCase.verifyEqual(pwd, expected)
         change(destination);
         testCase.verifyEqual(pwd, expected)
         expectedError = 'templateCoverage:primaryFailure';
         testCase.verifyError(@() testTemplateSharedHelpers.failInsideFolder( ...
            change, destination), expectedError)
         testCase.verifyEqual(pwd, expected)

         % A vanished original directory must not replace the primary outcome.
         cd(vanished)
         guard = change(destination);
         testCase.assertClass(guard, 'onCleanup')
         rmdir(vanished)
         clear guard
         expected = destination;
         testCase.verifyEqual(pwd, expected)
         clear restore
      end

      function updatecontentsUsesRealWriterAndH1Text(testCase)
         % The writer lists readable text; these files are never executed.
         update = tbx.internal.privatefunction('updatecontents');
         change = tbx.internal.privatefunction('withcd');
         mkdir(fullfile(testCase.Data, '+nested'))
         mkdir(fullfile(testCase.Data, '@Widget'))
         mkdir(fullfile(testCase.Data, 'empty'))
         files = {'sample.m', 'double.m.m', 'blank.m', 'plain.txt', ...
            fullfile('+nested', 'leaf.m'), fullfile('@Widget', 'method.m'), ...
            'onlyname.m', 'onlypercent.m', 'later.m', 'delayed.m'};
         contents = {'% sample computes a literal result.', ...
            '% double.m lists a double extension.', 'x = 1;', 'plain data', ...
            '% leaf describes the nested function.', '% method describes the method.', ...
            '% onlyname', '%', '% A later word remains.', ...
            sprintf('x = 1;\n%% delayed describes a following comment.')};
         for k = 1:numel(files)
            writelines(contents{k}, fullfile(testCase.Data, files{k}));
         end
         guard = change(testCase.Data);
         testCase.assertClass(guard, 'onCleanup')
         update([testCase.Data filesep]);
         returned = fileread(fullfile(testCase.Data, 'Contents.m'));
         expected = {'sample', 'Computes a literal result', ...
            'double', 'Lists a double extension', 'nested.leaf', 'Widget.method'};
         for k = 1:numel(expected)
            testCase.verifySubstring(returned, expected{k})
         end
         testCase.verifySubstring(returned, 'plain.txt')
         testCase.verifySubstring(returned, 'blank')
         update();
         clear guard
      end

      function makecontentsRunsTheRealWriter(testCase)
         % The fixed normal copy makes self-location part of the integration.
         root = fullfile(testCase.Root, 'normal');
         folder = fullfile(root, 'toolbox', '+tbx', '+coverageExample');
         mkdir(folder)
         empty = fullfile(root, 'toolbox', '+tbx', '+coverageEmpty');
         mkdir(empty)
         writelines('% sample computes the fixture result.', fullfile(folder, 'sample.m'));
         original = pwd;
         tbx.internal.makecontents('-nobackup');
         returned = fileread(fullfile(folder, 'Contents.m'));
         expected = 'tbx.coverageExample.sample';
         testCase.verifySubstring(returned, expected)
         testCase.verifySubstring(returned, 'Computes the fixture result')
         testCase.verifyFalse(isfile(fullfile(empty, 'Contents.m')))
         testCase.verifyEqual(pwd, original)
         tbx.internal.makecontents();
         testCase.verifyEqual(pwd, original)
         tbx.internal.makecontents('-nobackup');
         testCase.verifyEqual(pwd, original)
      end

      function missingToolboxRootReportsTheGuardError(testCase)
         % Only the root provider is replaced; the makecontents guard is real.
         returned = '';
         try
            fixtureMissing.internal.makecontents();
         catch failure
            returned = failure.message;
         end
         expected = 'toolbox folder not found';
         testCase.verifyEqual(returned, expected)
      end

      function makecontentsRestoresAfterWriterFailure(testCase, Existing, PartialWrite)
         % The unchanged caller must undo either kind of failed private write.
         root = fullfile(testCase.Root, 'rollback');
         original = fullfile(root, 'toolbox', '+fixtureRollback', 'Contents.m');
         if isfile(original)
            delete(original)
         end
         expectedBytes = sprintf('%% ORIGINAL INDEX\n');
         if Existing
            testTemplateSharedHelpers.writeText(original, expectedBytes);
         end
         save(fullfile(root, 'writer-control.mat'), 'PartialWrite');
         before = sort(string({dir(tempdir).name}));
         originalFolder = pwd;
         expectedError = 'template:test:forcedFailure';
         testCase.verifyError(@() fixtureRollback.internal.makecontents( ...
            '-nobackup'), expectedError)
         observed = load(fullfile(root, 'writer-control.mat'), 'ObservedFolder');
         expectedFolder = fullfile(root, 'toolbox', '+fixtureRollback');
         testCase.verifyEqual(observed.ObservedFolder, expectedFolder)

         % Rollback preserves prior bytes and leaves no temporary file or cd.
         if Existing
            testCase.verifyEqual(fileread(original), expectedBytes)
         else
            testCase.verifyFalse(isfile(original))
         end
         testCase.verifyEqual(pwd, originalFolder)
         testCase.verifyEqual(sort(string({dir(tempdir).name})), before)
      end

      function versionSupportsDefaultExplicitAndMissingFile(testCase)
         % Restore the copied data file before another method sees the fixture.
         root = fullfile(testCase.Root, 'normal');
         file = fullfile(root, 'toolbox', 'version.txt');
         original = fileread(file);
         restore = onCleanup(@() testTemplateSharedHelpers.writeText(file, original));
         writelines('  v2.3.4  ', file);
         expected = 'v2.3.4';
         testCase.verifyEqual(tbx.internal.version(), expected)
         testCase.verifyEqual(tbx.internal.version(root), expected)
         delete(file)
         expected = 'v0.1.0';
         testCase.verifyEqual(tbx.internal.version(root), expected)
         clear restore
      end

      function releaseHyphenIdentifierUsesLiteralExpectedValue(testCase)
         % The expected escape is specified directly, without another encoder.
         root = fullfile(testCase.Data, 'my-project');
         mkdir(fullfile(root, 'toolbox'))
         writelines('v3.4.5', fullfile(root, 'toolbox', 'version.txt'));
         returned = tbx.internal.releaseoptions(root);
         expected = "my--project-toolbox";
         testCase.verifyEqual(string(returned.Identifier), expected)
      end

      function releaseReadsARealPackagingDefinition(testCase)
         % The native provider must preserve explicit PRJ identity and name.
         root = fullfile(testCase.Data, 'configured');
         mkdir(fullfile(root, 'toolbox'))
         writelines('v3.4.5', fullfile(root, 'toolbox', 'version.txt'));
         writelines('function value = sample, value = 1; end', ...
            fullfile(root, 'toolbox', 'sample.m'));
         testCase.addTeardown(@() closetestproject(root));
         testTemplateSharedHelpers.writeLegacyProject(root, false);
         returned = tbx.internal.releaseoptions(root);
         expectedIdentifier = "12345678-1234-1234-1234-123456789abc";
         expectedName = "Configured toolbox fixture";
         expectedVersion = "3.4.5";
         testCase.verifyEqual(string(returned.Identifier), expectedIdentifier)
         testCase.verifyEqual(string(returned.ToolboxName), expectedName)
         testCase.verifyEqual(string(returned.ToolboxVersion), expectedVersion)
      end

      function releasePropagatesARealPackagingDefinitionError(testCase)
         % Recognized packaging XML with no root is not a tolerated no-task PRJ.
         root = fullfile(testCase.Data, 'badroot');
         mkdir(fullfile(root, 'toolbox'))
         testCase.addTeardown(@() closetestproject(root));
         testTemplateSharedHelpers.writeLegacyProject(root, true);
         expectedError = 'MATLAB:toolbox_packaging:packaging:RootNotDefinedInPRJ';
         testCase.verifyError(@() tbx.internal.releaseoptions(root), expectedError)
      end
   end

   methods (Static)
      function failInsideFolder(change, folder)
         % An independent primary error tests restoration during stack unwinding.
         guard = change(folder);
         assert(isa(guard, 'onCleanup'), 'templateCoverage:wrongGuard', ...
            'withcd must return its cleanup guard.')
         error('templateCoverage:primaryFailure', 'Deliberate primary failure.')
      end

      function writeText(file, text)
         % Restore text bytes without appending another newline.
         fid = fopen(file, 'w');
         assert(fid >= 0, 'templateCoverage:openFailed', 'Cannot open fixture file.')
         closeFile = onCleanup(@() fclose(fid));
         fwrite(fid, text, 'char');
         clear closeFile
      end

      function writeLegacyProject(root, missingRoot)
         % These are native provider inputs, not replacements for ToolboxOptions.
         % Qualification must confirm this minimal legacy schema on R2025b.
         folder = strrep(string(fullfile(root, 'toolbox')), '&', '&amp;');
         output = strrep(string(fullfile(root, 'fixture.mltbx')), '&', '&amp;');
         rootElement = "<fileset.rootdir><file>" + folder + ...
            "</file></fileset.rootdir>";
         if missingRoot
            rootElement = "<fileset.rootdir>undefined</fileset.rootdir>";
         end
         text = ["<?xml version=""1.0"" encoding=""utf-8""?>"; ...
            "<deployment-project><configuration target=""target.toolbox"">"; ...
            rootElement; ...
            "<param.guid>12345678-1234-1234-1234-123456789abc</param.guid>"; ...
            "<param.appname>Configured toolbox fixture</param.appname>"; ...
            "<param.version>9.9.9</param.version>"; ...
            "<fileset.depfun.included></fileset.depfun.included>"; ...
            "<param.company></param.company><param.email></param.email>"; ...
            "<param.authnamewatermark></param.authnamewatermark>"; ...
            "<param.description>Fixture description</param.description>"; ...
            "<param.summary>Fixture summary</param.summary>"; ...
            "<param.screenshot></param.screenshot>"; ...
            "<param.output>" + output + "</param.output>"; ...
            "</configuration></deployment-project>"];
         writelines(text, fullfile(root, 'fixture.prj'));
      end

      function prepareFixtures(template, root)
         % Known paths let native coverage instrument the actual copied files.
         source = fullfile(template, 'toolbox');
         names = {'normal', 'legacy', 'missing', 'rollback', 'zipinterleave'};
         for k = 1:numel(names)
            destination = fullfile(root, names{k});
            mkdir(destination)
            copyfile(source, fullfile(destination, 'toolbox'));
         end

         % Distinct namespaces prevent a selected predicate from leaking to tbx.
         legacy = fullfile(root, 'legacy', 'toolbox');
         movefile(fullfile(legacy, '+tbx'), fullfile(legacy, '+fixtureLegacy'));
         predicate = fullfile(legacy, '+fixtureLegacy', '+internal', 'private', ...
            'verLessThan.m');
         writelines(["function value = verLessThan(product, boundary)"; ...
            "   % Select only the legacy backupfile predicate in this fixture."; ...
            "   assert(strcmp(product, 'matlab') && strcmp(boundary, '9.3'));"; ...
            "   value = true;"; "end"], predicate);

         % The missing-root fixture exercises the real entry-point error guard.
         missing = fullfile(root, 'missing', 'toolbox');
         movefile(fullfile(missing, '+tbx'), fullfile(missing, '+fixtureMissing'));
         locator = fullfile(missing, '+fixtureMissing', '+internal', 'private', ...
            'toolboxpath.m');
         absent = strrep(fullfile(root, 'deliberately-absent'), '''', '''''');
         writelines(["function value = toolboxpath()"; ...
            "   % Supply a known absent directory to the unchanged guard."; ...
            "   value = '" + string(absent) + "';"; "end"], locator);

         % A fixed private writer selects failures without replacing the caller.
         rollback = fullfile(root, 'rollback', 'toolbox');
         movefile(fullfile(rollback, '+tbx'), fullfile(rollback, '+fixtureRollback'));
         writelines(["function value = sample()"; ...
            "   % Keep the top-level package eligible for contents generation."; ...
            "   value = 1;"; "end"], ...
            fullfile(rollback, '+fixtureRollback', 'sample.m'));
         control = strrep(fullfile(root, 'rollback', 'writer-control.mat'), '''', '''''');
         writer = fullfile(rollback, '+fixtureRollback', '+internal', 'private', ...
            'updatecontents.m');
         writelines(["function updatecontents()"; ...
            "   % Inject the accepted writer failure against owned fixture data."; ...
            "   state = load('" + string(control) + "');"; ...
            "   ObservedFolder = pwd;"; ...
            "   save('" + string(control) + "', 'ObservedFolder', '-append');"; ...
            "   if state.PartialWrite"; ...
            "      writelines('% PARTIAL', 'Contents.m');"; ...
            "   end"; ...
            "   error('template:test:forcedFailure', 'Prescribed failure.');"; ...
            "end"], writer);

         % Bind native ZIP before any fixture path is activated, then permit
         % deletion only of the copied file in this fixture's owned data folder.
         nativeZip = @zip;
         info = functions(nativeZip);
         assert(startsWith(info.file, [matlabroot filesep]), ...
            'templateCoverage:zipProvider', 'ZIP must resolve inside MATLAB.')
         allowedFolder = fullfile(root, 'zip-data');
         mkdir(allowedFolder)
         originalFile = fullfile(allowedFolder, 'payload.txt');
         config = fullfile(root, 'zip-provider.mat');
         save(config, 'nativeZip', 'allowedFolder', 'originalFile');
         ziproot = fullfile(root, 'zipinterleave', 'toolbox');
         movefile(fullfile(ziproot, '+tbx'), fullfile(ziproot, '+fixtureZip'));
         provider = fullfile(ziproot, '+fixtureZip', '+internal', 'private', 'zip.m');
         config = strrep(config, '''', '''''');
         writelines(["function zip(archive, source)"; ...
            "   % Run native ZIP, then simulate removal of only its copied input."; ...
            "   state = load('" + string(config) + "');"; ...
            "   assert(isequal(archive, source));"; ...
            "   assert(strcmp(fileparts(char(source)), state.allowedFolder));"; ...
            "   assert(~strcmp(source, state.originalFile) && isfile(source));"; ...
            "   feval(state.nativeZip, archive, source);"; ...
            "   assert(isfile([char(archive) '.zip']));"; ...
            "   delete(source);"; "end"], provider);
      end
   end
end
