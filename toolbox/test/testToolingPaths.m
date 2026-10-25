classdef testToolingPaths < matlab.unittest.TestCase
   %TESTTOOLINGPATHS Exercise portable roots and transactional namespace edits.

   properties
      % Every fixture belongs to one disposable root with registered cleanup.
      Scratch
      Template
   end

   methods (TestMethodSetup)
      function ownFixture(testCase)
         import matlab.unittest.fixtures.TemporaryFolderFixture
         import matlab.unittest.fixtures.PathFixture
         temp = testCase.applyFixture(TemporaryFolderFixture);
         testCase.Scratch = temp.Folder;
         testCase.Template = fileparts(fileparts(mfilename('fullpath')));
         testCase.applyFixture(PathFixture( ...
            fullfile(testCase.Template, 'toolbox')));
      end
   end

   methods (Test)
      function nestedCodeRootUsesProjectMarker(testCase)
         % The fixture, rather than fileparts counts, specifies both roots.
         project = fullfile(testCase.Scratch, 'Dotted.Parent', 'Project');
         code = fullfile(project, 'source', 'deep', 'code');
         testCase.copyTooling(code, 'nestedfixture');
         writelines('[project]', fullfile(project, 'mproject.toml'));
         returned = nestedfixture.internal.buildpath();
         testCase.verifyEqual(returned, code)
         returned = nestedfixture.internal.matfilepath('sample.mat');
         testCase.verifyEqual(returned, fullfile(project, 'data', 'sample.mat'))
      end

      function copiedToolboxNeedsNoProjectMarker(testCase)
         % A conventional toolbox folder stays copy-portable on its own.
         project = fullfile(testCase.Scratch, 'Mixed Case.Parent');
         code = fullfile(project, 'toolbox');
         testCase.copyTooling(code, 'portablefixture');
         returned = portablefixture.internal.matfilepath('sample.mat');
         testCase.verifyEqual(returned, fullfile(project, 'data', 'sample.mat'))
         returned = portablefixture.internal.buildpath('+portablefixture');
         testCase.verifyEqual(returned, fullfile(code, '+portablefixture'))
      end

      function missingMarkerHasNamedFailure(testCase)
         % An arbitrary code-folder name provides no evidence of project root.
         code = fullfile(testCase.Scratch, 'customcode');
         testCase.copyTooling(code, 'missingfixture');
         testCase.verifyError( ...
            @() missingfixture.internal.matfilepath('sample.mat'), ...
            'projectpath:projectNotFound')
      end

      function nestedPackageRetainsOuterNamespace(testCase)
         % Additional package levels must not become the shipped-code root.
         code = fullfile(testCase.Scratch, 'toolbox');
         internal = fullfile(code, '+outerfixture', '+tools', '+internal');
         mkdir(fileparts(internal))
         copyfile(fullfile(testCase.Template, 'toolbox', '+tbx', ...
            '+internal'), internal);
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture(code));
         returned = outerfixture.tools.internal.buildpath();
         testCase.verifyEqual(returned, code)
         getName = outerfixture.tools.internal.privatefunction('mpackagename');
         [returned, withplus] = getName();
         testCase.verifyEqual(returned, 'outerfixture')
         testCase.verifyEqual(withplus, '+outerfixture')
      end

      function installedPathUsesRenamedNamespacePreference(testCase)
         % The copied namespace selects its own preference unless named explicitly.
         code = fullfile(testCase.Scratch, 'Mixed Case.Parent', 'toolbox');
         testCase.copyTooling(code, 'preferencefixture');
         groups = {'preferencefixture', 'tbx'};
         destinations = {fullfile(testCase.Scratch, 'renamed install'), ...
            fullfile(testCase.Scratch, 'explicit install')};

         % Restore both preferences even if lookup or an assertion fails.
         for index = 1:numel(groups)
            group = groups{index};
            if ispref(group, 'install_path')
               original = getpref(group, 'install_path');
               testCase.addTeardown(@setpref, group, 'install_path', original);
            else
               testCase.addTeardown(@() testCase.removeInstallPreference(group));
            end
            setpref(group, 'install_path', destinations{index});
         end

         getInstallPath = preferencefixture.internal.privatefunction('installpath');
         returned = getInstallPath();
         expected = destinations{1};
         testCase.verifyEqual(returned, expected)
         returned = getInstallPath('tbx');
         expected = destinations{2};
         testCase.verifyEqual(returned, expected)
      end

      function namespaceDryRunAndTokens(testCase)
         % Prefix-like identifiers and sandbox text are outside the rewrite.
         folder = fullfile(testCase.Scratch, 'Mixed Case folder');
         mkdir(fullfile(folder, 'sandbox'))
         original = ['a=tbx.fn; b=@tbx.fn; c=''tbx.fn''; ' ...
            'd="tbx.fn"; e=mytbx.fn; f=other.tbx.fn; % +tbx +TBX'];
         expected = ['a=MiXeD.fn; b=@MiXeD.fn; c=''MiXeD.fn''; ' ...
            'd="MiXeD.fn"; e=mytbx.fn; f=other.tbx.fn; % +MiXeD +MIXED'];
         file = fullfile(folder, 'tokens.m');
         sandbox = fullfile(folder, 'sandbox', 'sentinel.m');
         testCase.writeText(file, original);
         testCase.writeText(sandbox, original);
         tbx.internal.replacePackagePrefix([folder filesep], ...
            '+tbx', 'MiXeD.', true);
         testCase.verifyEqual(fileread(file), original)
         tbx.internal.replacePackagePrefix(folder, '+tbx', 'MiXeD.', false);
         testCase.verifyEqual(fileread(file), expected)
         testCase.verifyEqual(fileread(sandbox), original)
      end

      function invalidNamespaceWritesNothing(testCase)
         % Reject malformed names before any file can be altered.
         file = fullfile(testCase.Scratch, 'sentinel.m');
         testCase.writeText(file, 'tbx.fn()');
         testCase.verifyError(@() tbx.internal.replacePackagePrefix( ...
            testCase.Scratch, 'tbx', '../escape', false), ...
            'replacePackagePrefix:invalidPrefix')
         testCase.verifyEqual(fileread(file), 'tbx.fn()')
      end

      function writeFailureRestoresEarlierFile(testCase)
         % A real denied write must restore an earlier successful rewrite.
         first = fullfile(testCase.Scratch, 'a.m');
         last = fullfile(testCase.Scratch, 'z.m');
         testCase.writeText(first, 'tbx.first()');
         testCase.writeText(last, 'tbx.last()');
         testCase.addTeardown(@() fileattrib(last, '+w'));
         testCase.assertTrue(fileattrib(last, '-w'))
         testCase.verifyError(@() tbx.internal.replacePackagePrefix( ...
            testCase.Scratch, 'tbx', 'renamed', false), ...
            'replacePackagePrefix:writeFailed')
         testCase.verifyEqual(fileread(first), 'tbx.first()')
         testCase.verifyEqual(fileread(last), 'tbx.last()')
      end
   end

   methods (Access = private)
      function copyTooling(testCase, code, namespace)
         % Use the shipped internals without adding the maintained libraries.
         mkdir(code)
         copyfile(fullfile(testCase.Template, 'toolbox', '+tbx'), ...
            fullfile(code, ['+' namespace]));
         testCase.applyFixture(matlab.unittest.fixtures.PathFixture(code));
      end

      function removeInstallPreference(~, group)
         % Teardown must tolerate a preference write that failed before creation.
         if ispref(group, 'install_path')
            rmpref(group, 'install_path');
         end
      end

      function writeText(~, file, text)
         % Exact bytes make newline changes observable in rollback checks.
         fid = fopen(file, 'wb');
         cleanup = onCleanup(@() fclose(fid));
         fwrite(fid, text, 'char');
         clear cleanup
      end
   end
end
