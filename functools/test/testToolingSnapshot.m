classdef testToolingSnapshot < matlab.unittest.TestCase
   %TESTTOOLINGSNAPSHOT Exercise local provenance and guarded tooling refresh.

   properties
      repoRoot
      scratchRoot
   end

   methods (TestClassSetup)
      function setupPaths(testCase)
         % Keep every disposable source and project under one owned root.
         testCase.repoRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
            fullfile(testCase.repoRoot, 'functools')));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
            fullfile(testCase.repoRoot, 'toolbox', 'toolbox')));
         temporary = testCase.applyFixture( ...
            matlab.unittest.fixtures.TemporaryFolderFixture);
         testCase.scratchRoot = temporary.Folder;
      end
   end

   methods (Test)
      function templateCatalogueCoversEveryPrivateHelper(testCase)
         % The requirement names 11 shared sources and nine template owners.
         returned = toolingsnapshot('check', ...
            fullfile(testCase.repoRoot, 'toolbox'), ...
            SourceRoot=testCase.repoRoot);
         private = startsWith(string({returned.files.destination}), ...
            'toolbox/+tbx/+internal/private/');
         owners = string({returned.files(private).owner});
         expected = [11 9];
         testCase.verifyEqual([sum(owners == "shared") ...
            sum(owners == "template")], expected)
         testCase.verifyTrue(returned.success)
      end

      function freshRenamedStampAndLocalRuntime(testCase)
         % A copied project must work with neither source libraries nor checkout.
         [source, project] = testCase.fixture('localruntime');
         tbx.internal.replacePackagePrefix(project, 'tbx', 'sprout', false);
         movefile(fullfile(project, 'toolbox', '+tbx'), ...
            fullfile(project, 'toolbox', '+sprout'));
         returned = toolingsnapshot('stamp', project, ...
            SourceRoot=source, Namespace='sprout');
         testCase.verifyTrue(returned.success)
         testCase.verifyTrue(isfile(returned.snapshot))
         toolingsnapshot('check', project, SourceRoot=source);
         movefile(source, source + "-unavailable");
         returned = toolingsnapshot('check', project);
         testCase.verifyEqual(returned.comparison, 'recorded-local')

         % Real completion callers exercise private recursion and base arrayfun.
         deep = fullfile(project, 'deep', 'nested', 'private');
         mkdir(deep);
         testCase.write(fullfile(deep, 'deepProbe.m'), ...
            'function value = deepProbe; value = 7; end');
         oldPath = path;
         cleanup = onCleanup(@() path(oldPath));
         restoredefaultpath;
         addpath(fullfile(project, 'toolbox'));
         returned = sprout.internal.completions('privatefunction');
         testCase.verifyTrue(any(string(returned) == "deepProbe"))
         returned = sprout.internal.figfilepath('nested', "plot");
         expected = fullfile(project, 'figs', 'nested', 'plot.png');
         testCase.verifyEqual(string(returned), string(expected))
         clear cleanup
      end

      function localEditPreventsRefreshAndPreservesAllBytes(testCase)
         % A deliberate managed edit is not permission to replace it.
         [source, project] = testCase.fixture('localedit');
         toolingsnapshot('stamp', project, SourceRoot=source);
         filename = fullfile(project, 'toolbox', '+tbx', '+internal', 'isonpath.m');
         testCase.append(filename, newline + "% Project edit" + newline);
         expected = fileread(filename);
         provenance = fileread(fullfile(project, 'tooling-provenance.json'));
         testCase.verifyError(@() toolingsnapshot('check', project), ...
            'toolingsnapshot:drift')
         testCase.verifyError(@() toolingsnapshot('refresh', project, ...
            SourceRoot=source), 'toolingsnapshot:drift')
         testCase.verifyEqual(fileread(filename), expected)
         testCase.verifyEqual(fileread(fullfile(project, ...
            'tooling-provenance.json')), provenance)
      end

      function explicitRefreshPreservesProjectOwnedFiles(testCase)
         % Update maintained tooling while retaining both listed and new files.
         [source, project] = testCase.fixture('refresh');
         returned = toolingsnapshot('stamp', project, SourceRoot=source);
         entry = returned.files(strcmp({returned.files.destination}, '.gitignore'));
         testCase.assertEqual(numel(entry), 1)
         testCase.verifyEqual(entry.owner, 'project')
         testCase.verifyEqual(entry.rule, 'manual-reconciliation')
         owned = fullfile(project, 'projectfile.m');
         sentinel = fullfile(project, 'my-analysis.m');
         testCase.append(owned, newline + "% Local project settings" + newline);
         testCase.write(sentinel, '% Project-owned sentinel');
         ignore = fullfile(project, '.gitignore');
         testCase.append(ignore, newline + "/private-results/" + newline);
         expectedOwned = fileread(owned);
         expectedSentinel = fileread(sentinel);
         expectedIgnore = fileread(ignore);
         toolingsnapshot('check', project);
         relative = fullfile('toolbox', '+tbx', '+internal', 'isonpath.m');
         maintained = fullfile(source, 'toolbox', relative);
         testCase.append(maintained, newline + "% Maintained source update" + newline);
         testCase.verifyError(@() toolingsnapshot('check', project, ...
            SourceRoot=source), 'toolingsnapshot:drift')
         returned = toolingsnapshot('refresh', project, SourceRoot=source);
         testCase.verifyTrue(returned.success)
         testCase.verifyEqual(fileread(fullfile(project, relative)), ...
            fileread(maintained))
         testCase.verifyEqual(fileread(owned), expectedOwned)
         testCase.verifyEqual(fileread(sentinel), expectedSentinel)
         testCase.verifyEqual(fileread(ignore), expectedIgnore)
         toolingsnapshot('check', project, SourceRoot=source);
      end

      function sourceOnlyDriftNamesItsOwner(testCase)
         % Project-owned source updates need a named manual-reconciliation report.
         [source, project] = testCase.fixture('sourceonly');
         toolingsnapshot('stamp', project, SourceRoot=source);
         testCase.append(fullfile(source, 'toolbox', 'projectfile.m'), newline);
         try
            toolingsnapshot('check', project, SourceRoot=source);
            testCase.assertFail('A changed source fingerprint must fail.');
         catch failure
            testCase.verifyEqual(failure.identifier, 'toolingsnapshot:sourceDrift')
            testCase.verifySubstring(failure.message, 'projectfile.m')
            testCase.verifySubstring(failure.message, 'manual-reconciliation')
         end
      end

      function unknownAndMissingPrivateFilesFail(testCase)
         % Private lookup rejects both an added helper and a missing helper.
         [source, project] = testCase.fixture('inventory');
         folder = fullfile(project, 'toolbox', '+tbx', '+internal', 'private');
         extra = fullfile(folder, 'unclassified.m');
         testCase.write(extra, 'function unclassified; end');
         testCase.verifyError(@() toolingsnapshot('stamp', project, ...
            SourceRoot=source), 'toolingsnapshot:inventory')
         delete(extra);
         delete(fullfile(folder, 'withcd.m'));
         testCase.verifyError(@() toolingsnapshot('stamp', project, ...
            SourceRoot=source), 'toolingsnapshot:inventory')
         testCase.verifyFalse(isfile(fullfile(project, 'tooling-provenance.json')))
      end

      function isoctaveAppendedByteFails(testCase)
         % Raw-byte equality must reject even a trailing newline.
         [source, project] = testCase.fixture('isoctave');
         filename = fullfile(project, 'toolbox', '+tbx', '+internal', ...
            'private', 'isoctave.m');
         testCase.append(filename, newline);
         testCase.verifyError(@() toolingsnapshot('stamp', project, ...
            SourceRoot=source), 'toolingsnapshot:drift')
      end

      function changedSharedSourceFails(testCase)
         % A changed library source cannot hide behind an unchanged template.
         [source, project] = testCase.fixture('source');
         testCase.append(fullfile(source, 'functools', 'foldscase.m'), newline);
         testCase.verifyError(@() toolingsnapshot('stamp', project, ...
            SourceRoot=source), 'toolingsnapshot:drift')
      end

      function eitherPinnedSideFails(testCase)
         % Pinned variants require classification again when either file changes.
         [source, project] = testCase.fixture('pinnedsource');
         testCase.append(fullfile(source, 'libcells', 'cellmap.m'), newline);
         testCase.verifyError(@() toolingsnapshot('stamp', project, ...
            SourceRoot=source), 'toolingsnapshot:drift')
         [source, project] = testCase.fixture('pinnedcopy');
         testCase.append(fullfile(source, 'toolbox', 'toolbox', '+tbx', ...
            '+internal', 'private', 'backupfile.m'), newline);
         testCase.verifyError(@() toolingsnapshot('stamp', project, ...
            SourceRoot=source), 'toolingsnapshot:drift')
      end

      function staleAndMultipleTransformsFail(testCase)
         % Missing and ambiguous anchors cannot broaden an allowed difference.
         [source, project] = testCase.fixture('stale');
         catalogueFile = fullfile(source, 'toolbox', 'tooling-sources.json');
         data = jsondecode(fileread(catalogueFile));
         index = find(strcmp({data.shared.source}, 'libsys/listfiles.m'));
         data.shared(index).transforms(1).before = 'Absent transformation anchor';
         testCase.write(catalogueFile, jsonencode(data));
         testCase.verifyError(@() toolingsnapshot('stamp', project, ...
            SourceRoot=source), 'toolingsnapshot:staleTransform')
         data.shared(index).transforms(1).before = newline;
         testCase.write(catalogueFile, jsonencode(data));
         testCase.verifyError(@() toolingsnapshot('stamp', project, ...
            SourceRoot=source), 'toolingsnapshot:staleTransform')
      end

      function missingCatalogueAndProvenanceFail(testCase)
         % Neither missing metadata nor an implicit source grants write permission.
         [source, project] = testCase.fixture('metadata');
         testCase.verifyError(@() toolingsnapshot('check', project), ...
            'toolingsnapshot:missingProvenance')
         testCase.verifyError(@() toolingsnapshot('stamp', project), ...
            'toolingsnapshot:sourceRequired')
         delete(fullfile(source, 'toolbox', 'tooling-sources.json'));
         testCase.verifyError(@() toolingsnapshot('stamp', project, ...
            SourceRoot=source), 'toolingsnapshot:missingCatalogue')
      end
   end

   methods (Access = private)
      function [source, project] = fixture(testCase, name)
         % Copy real maintained inputs so tests cannot invent accepted baselines.
         folder = fullfile(testCase.scratchRoot, name);
         source = string(fullfile(folder, 'source'));
         project = string(fullfile(folder, 'project'));
         mkdir(source);
         copyfile(fullfile(testCase.repoRoot, 'toolbox'), fullfile(source, 'toolbox'));
         data = jsondecode(fileread(fullfile(source, 'toolbox', ...
            'tooling-sources.json')));
         for k = 1:numel(data.shared)
            relative = data.shared(k).source;
            destination = fullfile(source, relative);
            if ~isfolder(fileparts(destination))
               mkdir(fileparts(destination));
            end
            copyfile(fullfile(testCase.repoRoot, relative), destination);
         end
         copyfile(fullfile(source, 'toolbox'), project);
      end
   end

   methods (Static, Access = private)
      function write(filename, text)
         % Check fixture writes so setup failures cannot mimic product failures.
         [fid, message] = fopen(filename, 'wb');
         assert(fid >= 0, 'testToolingSnapshot:write', '%s', message);
         cleanup = onCleanup(@() fclose(fid));
         bytes = unicode2native(char(text), 'UTF-8');
         assert(fwrite(fid, bytes, 'uint8') == numel(bytes));
         clear cleanup
      end

      function append(filename, text)
         % Append bytes without normalizing the preserved source text.
         original = fileread(filename);
         testToolingSnapshot.write(filename, [original char(text)]);
      end
   end
end
