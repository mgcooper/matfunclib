classdef testMakedocs < matlab.unittest.TestCase
   %TESTMAKEDOCS Build real help pages from an isolated stamped toolbox.
   %
   % Function-page checks need m2html on the path or in M2HTML_PATH. The
   % fixture copies that installation before a custom template can change it.

   properties
      % Each method owns its toolbox and outputs below the launcher's temp root.
      TemplateRoot
      Scratch
      Root
      EngineSource
   end

   properties (TestParameter)
      % Resolve dependencies through each supported entry, without activate.
      Resolution = {'option', 'environment', 'path'}
      Namespace = {'tbx', 'portable'}
   end

   methods (TestMethodSetup)
      function createToolbox(testCase)
         % Copy the production entry and its dependency closure before running it.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         testCase.TemplateRoot = fileparts(fileparts(mfilename('fullpath')));
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         testCase.Scratch = fixture.Folder;
         testCase.Root = fullfile(testCase.Scratch, 'project');
         internal = fullfile(testCase.Root, 'toolbox', '+tbx', '+internal');
         mkdir(fullfile(internal, 'private'))
         source = fullfile(testCase.TemplateRoot, 'toolbox', '+tbx', '+internal');
         copyfile(fullfile(source, 'makedocs.m'), internal);
         helpers = ["projectpath", "toolboxpath", "mpackagename", ...
            "withcd", "isoctave", "convertlivescripts", "backupfile", ...
            "droprepeatedimages"];
         for name = helpers
            copyfile(fullfile(source, 'private', name + ".m"), ...
               fullfile(internal, 'private'));
         end

         % Capture the installed dependency before each case changes resolution.
         testCase.EngineSource = getenv('M2HTML_PATH');
         if isempty(testCase.EngineSource)
            testCase.EngineSource = fileparts(which('m2html'));
         end
         previous = getenv('M2HTML_PATH');
         testCase.addTeardown(@setenv, 'M2HTML_PATH', previous);

         % Known inputs distinguish published content from empty output folders.
         docs = fullfile(testCase.Root, 'toolbox', 'docs');
         mkdir(docs)
         mkdir(fullfile(testCase.Root, 'toolbox', 'demos', 'mfiles'))
         writelines(["%% Getting started"; "% Shared template fixture."; ...
            "disp('DOC_SOURCE_SEVEN')"; "disp(7 * 11)"], ...
            fullfile(docs, 'GettingStarted.m'));
         writelines(["%% Reference"; "% A second shared documentation source."; ...
            "disp('REFERENCE_SOURCE_ELEVEN')"], fullfile(docs, 'reference.m'));
         writelines('preserved input', fullfile(docs, 'notes.txt'));
         writelines(["function returned = addone(value)"; ...
            "   %ADDONE Add one to the supplied value."; ...
            "   % A known public function gives m2html a real source page."; ...
            "   returned = value + 1;"; "end"], ...
            fullfile(testCase.Root, 'toolbox', '+tbx', 'addone.m'));
      end
   end

   methods (Test)
      function docpagesUseEverySourceAndPackageName(testCase, Namespace)
         % Package discovery must survive the template's namespace rename.
         shipped = fullfile(testCase.Root, 'toolbox');
         if ~strcmp(Namespace, 'tbx')
            movefile(fullfile(shipped, '+tbx'), fullfile(shipped, ['+' Namespace]));
         end
         testCase.addToolboxToPath();
         before = path;
         feval([Namespace '.internal.makedocs'], 'docpages', 'demos');
         html = fullfile(shipped, 'docs', 'html');
         returned = fileread(fullfile(html, 'GettingStarted.html'));
         testCase.verifySubstring(returned, 'DOC_SOURCE_SEVEN')
         testCase.verifyMatches(returned, ...
            '(?s)<pre class="codeoutput">\s*DOC_SOURCE_SEVEN\s+77\s*</pre>')
         testCase.verifySubstring(fileread(fullfile(html, 'reference.html')), ...
            'REFERENCE_SOURCE_ELEVEN')
         expected = returned;
         returned = fileread(fullfile(testCase.Root, 'docs', 'index.html'));
         testCase.verifyEqual(returned, expected)
         testCase.verifyFalse(isfile(fullfile(html, 'notes.html')))
         testCase.verifyEqual(path, before)
         testCase.preserveOutputs(['docpages-' Namespace]);
      end

      function functionsResolveNativeM2html(testCase, Resolution)
         % A real engine must write public pages through all three resolutions.
         engine = testCase.copyEngine();
         testCase.addToolboxToPath();
         if strcmp(Resolution, 'environment')
            setenv('M2HTML_PATH', engine)
         elseif strcmp(Resolution, 'path')
            setenv('M2HTML_PATH', '')
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(engine));
         else
            setenv('M2HTML_PATH', fullfile(testCase.Scratch, 'absent'))
         end
         oldpath = path;
         oldfolder = pwd;
         if strcmp(Resolution, 'option')
            tbx.internal.makedocs(Parts="functions", M2htmlPath=engine);
         else
            tbx.internal.makedocs('functions');
         end
         html = fullfile(testCase.Root, 'toolbox', 'docs', 'html', 'm2html');
         testCase.verifyTrue(isfile(fullfile(html, 'function_index.html')))
         returned = fileread(fullfile(html, '+tbx', 'addone.html'));
         testCase.verifySubstring(returned, 'ADDONE')
         testCase.verifyFalse(isfolder(fullfile(html, '+tbx', '+internal')))
         testCase.verifyEqual(path, oldpath)
         testCase.verifyEqual(pwd, oldfolder)
         testCase.preserveOutputs(['functions-' Resolution]);
      end

      function shippedTemplateIsUsed(testCase)
         % A marker in a project template must reach the native engine's pages.
         engine = testCase.copyEngine();
         target = fullfile(testCase.Root, 'toolbox', 'docs', 'templates', ...
            'm2html', 'shared_test');
         mkdir(fileparts(target))
         copyfile(fullfile(engine, 'templates', 'blue'), target);
         page = fullfile(target, 'mfile.tpl');
         writelines('<!-- SHARED_TEMPLATE_MARKER -->', page, WriteMode='append');
         testCase.addToolboxToPath();
         tbx.internal.makedocs('functions', M2htmlPath=engine, ...
            Template='shared_test');
         returned = fileread(fullfile(testCase.Root, 'toolbox', 'docs', ...
            'html', 'm2html', '+tbx', 'addone.html'));
         testCase.verifySubstring(returned, 'SHARED_TEMPLATE_MARKER')
         testCase.verifyTrue(isfile(fullfile(engine, 'templates', ...
            'shared_test', 'mfile.tpl')))
         testCase.preserveOutputs('shipped-template');
      end

      function searchRunsAfterSelectedPages(testCase)
         % A registered scratch product lets the native search builder index it.
         engine = testCase.copyEngine();
         info = ["<?xml version=""1.0"" encoding=""utf-8""?>"; ...
            "<productinfo>"; "<matlabrelease>R2025b</matlabrelease>"; ...
            "<name>Template source fixture</name>"; "<type>toolbox</type>"; ...
            "<icon></icon>"; "<help_location>docs/html</help_location>"; ...
            "<help_contents_icon></help_contents_icon>"; "</productinfo>"];
         writelines(info, fullfile(testCase.Root, 'toolbox', 'info.xml'));
         % The native help catalog also requires a TOC with a real landing page.
         html = fullfile(testCase.Root, 'toolbox', 'docs', 'html');
         mkdir(html)
         writelines(["<?xml version=""1.0"" encoding=""utf-8""?>"; ...
            "<toc version=""2.0"">"; ...
            "<tocitem target=""GettingStarted.html"">Template source fixture</tocitem>"; ...
            "</toc>"], fullfile(html, 'helptoc.xml'));
         testCase.addToolboxToPath();
         tbx.internal.makedocs(Parts=["docpages", "functions", "docsearch"], ...
            M2htmlPath=engine);
         testCase.verifyTrue(isfile(fullfile(html, 'reference.html')))
         testCase.verifyTrue(isfile(fullfile(html, 'm2html', '+tbx', 'addone.html')))
         returned = dir(fullfile(html, 'helpsearch*'));
         testCase.assertNumElements(returned, 1)
         testCase.verifyTrue(returned.isdir)
         contents = dir(fullfile(returned.folder, returned.name, '**', '*'));
         testCase.verifyTrue(any([contents.bytes] > 0))
         % The default repeat build must select all four template parts too.
         setenv('M2HTML_PATH', engine)
         tbx.internal.makedocs();
         testCase.verifyTrue(isfile(fullfile(html, 'reference.html')))
         testCase.preserveOutputs('search');
      end

      function publishedPagesRetainDistinctFigures(testCase)
         % Real publish can repeat captures; the shared call must retain both plots.
         source = fullfile(testCase.Root, 'toolbox', 'docs', 'figures.m');
         writelines(["%% First figure"; ...
            "figure('Visible', 'on'); plot([0 1], [0 1]);"; ...
            "%% Second figure"; ...
            "figure('Visible', 'on'); plot([0 1], [1 0]);"; ...
            "%% Text after the figures"; "disp('FIGURE_SOURCE_END')"], source);
         testCase.addToolboxToPath();
         before = findall(groot, 'Type', 'figure');
         testCase.addTeardown(@() close(setdiff( ...
            findall(groot, 'Type', 'figure'), before)));
         tbx.internal.makedocs('docpages');
         html = fullfile(testCase.Root, 'toolbox', 'docs', 'html');
         page = fileread(fullfile(html, 'figures.html'));
         testCase.preserveOutputs('published-figures');
         names = regexp(page, 'src="(figures[^" ]*\.png)"', 'tokens');
         testCase.assertNumElements(names, 2)
         first = imread(fullfile(html, names{1}{1}));
         second = imread(fullfile(html, names{2}{1}));
         testCase.verifyFalse(isequal(first, second))
         testCase.verifySubstring(page, 'FIGURE_SOURCE_END')
      end

      function liveScriptsStillExportAndConvert(testCase)
         % Exercise the existing live-script branch with the shipped seed file.
         demos = fullfile(testCase.Root, 'toolbox', 'demos');
         copyfile(fullfile(testCase.TemplateRoot, 'toolbox', ...
            'gettingStarted.mlx'), fullfile(demos, 'fixtureDemo.mlx'));
         testCase.addToolboxToPath();
         tbx.internal.makedocs('demos');
         html = fullfile(testCase.Root, 'toolbox', 'docs', 'html', ...
            'fixtureDemo.html');
         testCase.verifyTrue(isfile(html))
         returned = fileread(html);
         testCase.verifySubstring(returned, 'Example Usage')
         returned = fileread(fullfile(demos, 'mfiles', 'fixtureDemo.m'));
         testCase.verifySubstring(returned, 'Add two positive numbers')
         testCase.verifyTrue(isfile(fullfile(demos, 'fixtureDemo.mlx')))
         testCase.preserveOutputs('demos');
      end

      function missingDependencyAndTemplateAreReported(testCase)
         % Invalid dependency choices must fail before changing caller state.
         engine = testCase.copyEngine();
         testCase.addToolboxToPath();
         oldpath = path;
         oldfolder = pwd;
         testCase.verifyError(@() tbx.internal.makedocs('functions', ...
            M2htmlPath=fullfile(testCase.Scratch, 'missing')), ...
            'makedocs:m2htmlNotFound')
         testCase.verifyError(@() tbx.internal.makedocs('functions', ...
            M2htmlPath=engine, Template='missing-template'), ...
            'makedocs:templateNotFound')
         testCase.verifyError(@() tbx.internal.makedocs('functions', ...
            M2htmlPath=engine, Template='../outside'), ...
            'makedocs:invalidTemplate')
         testCase.verifyEqual(path, oldpath)
         testCase.verifyEqual(pwd, oldfolder)
      end

      function engineFailureRestoresCallerState(testCase)
         % A real incomplete template makes m2html fail after entering the toolbox.
         engine = testCase.copyEngine();
         mkdir(fullfile(engine, 'templates', 'incomplete'))
         testCase.addToolboxToPath();
         oldpath = path;
         oldfolder = pwd;
         returned = false;
         try
            tbx.internal.makedocs('functions', M2htmlPath=engine, ...
               Template='incomplete');
         catch exception
            returned = any(strcmp({exception.stack.name}, 'm2html'));
         end
         testCase.verifyTrue(returned)
         testCase.verifyEqual(path, oldpath)
         testCase.verifyEqual(pwd, oldfolder)
      end

      function sourceFoldersAndPartsAreValidated(testCase)
         % Missing docs must not become an empty successful publication.
         rmdir(fullfile(testCase.Root, 'toolbox', 'docs'), 's')
         testCase.addToolboxToPath();
         testCase.verifyError(@() tbx.internal.makedocs('docpages'), ...
            'makedocs:docsNotFound')
         returned = false;
         try
            tbx.internal.makedocs(Parts='not-a-part');
         catch
            returned = true;
         end
         testCase.verifyTrue(returned)
      end
   end

   methods (Access = private)
      function addToolboxToPath(testCase)
         % Fixtures restore the test caller's path after this stamped copy runs.
         import matlab.unittest.fixtures.PathFixture
         testCase.applyFixture(PathFixture(fullfile(testCase.Root, 'toolbox')));
         rehash;
      end

      function folder = copyEngine(testCase)
         % Copy m2html so tests can write templates without changing the
         % installation.
         testCase.assertTrue(isfile(fullfile(testCase.EngineSource, 'm2html.m')), ...
            'Set M2HTML_PATH or add the installed m2html folder to the path.')
         folder = fullfile(testCase.Scratch, 'm2html');
         copyfile(testCase.EngineSource, folder);
      end

      function preserveOutputs(testCase, name)
         % The qualification launcher can retain actual outputs before teardown.
         folder = getenv('MATFUNCLIB_DOCS_ARTIFACTS');
         if ~isempty(folder)
            if ~isfolder(folder)
               mkdir(folder)
            end
            copyfile(fullfile(testCase.Root, 'toolbox', 'docs'), ...
               fullfile(folder, name));
         end
      end
   end
end
