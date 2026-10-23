classdef testTrackedCallers < matlab.unittest.TestCase
   %TESTTRACKEDCALLERS Exercise native analysis with independent source fixtures.
   % Fixtures are indexed in disposable Git repositories, without commits.
   % No analyzed function runs; its source determines the expected binding.

   properties
      % Each method owns its files and path additions through MATLAB fixtures.
      Root string
   end

   methods (TestClassSetup)
      function locateChecker(testCase)
         %LOCATECHECKER Keep the development checker available to every fixture.
         import matlab.unittest.fixtures.PathFixture
         folder = fileparts(fileparts(mfilename('fullpath')));
         testCase.applyFixture(PathFixture(folder));
      end
   end

   methods (TestMethodSetup)
      function createRepository(testCase)
         %CREATEREPOSITORY Isolate Git, source files and path restoration.
         import matlab.unittest.fixtures.TemporaryFolderFixture
         import matlab.unittest.fixtures.PathFixture
         fixture = testCase.applyFixture(TemporaryFolderFixture);
         testCase.Root = string(fixture.Folder);
         testCase.git("git init --quiet");
         testCase.applyFixture(PathFixture(testCase.Root, ...
            'IncludingSubfolders', true));
      end
   end

   methods (Test)
      function accountsForNestedPathsAndTrackedHelpers(testCase)
         %ACCOUNTSFORNESTEDPATHSANDTRACKEDHELPERS Compare the real Git input set.
         testCase.write('folder with spaces/guard_main.m', [ ...
            "function y=guard_main(x)"; "y=guard_dependency(x);"; "end"]);
         testCase.write('nested/guard_dependency.m', [ ...
            "function y=guard_dependency(x)"; "y=x+1;"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = report.ReportedPaths;
         expected = ["folder with spaces/guard_main.m"; ...
            "nested/guard_dependency.m"];
         testCase.verifyEqual(returned, expected)
         returned = [report.InputsAccountedFor, report.GuardPassed];
         expected = [true, true];
         testCase.verifyEqual(returned, expected)
         site = testCase.site(report, 'guard_dependency');
         returned = site.Status;
         expected = "tracked";
         testCase.verifyEqual(returned, expected)
      end

      function reportsAbsentTargetWithoutExecutingCaller(testCase)
         %REPORTSABSENTTARGETWITHOUTEXECUTINGCALLER Expose analyzer omissions.
         testCase.write('guard_absent.m', [ ...
            "function y=guard_absent(x)"; ...
            "y=guard_never_present(x);"; ...
            "error('guard_fixture:executed','Source must not run.');"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         site = testCase.site(report, 'guard_never_present');
         returned = [site.Status, string(report.GuardPassed)];
         expected = ["unresolved-name", "false"];
         testCase.verifyEqual(returned, expected)
         returned = string({report.Inputs.AnalyzerState});
         expected = "analyzed";
         testCase.verifyEqual(returned, expected)
      end

      function trackedPcodeCountsAsADependency(testCase)
         %TRACKEDPCODECOUNTSASADEPENDENCY Separate parser inputs from Git membership.
         testCase.write('guard_pcaller.m', [ ...
            "function y=guard_pcaller(x)"; "y=guard_packed(x);"; "end"]);
         testCase.write('guard_packed.m', [ ...
            "function y=guard_packed(x)"; "y=x+1;"; "end"]);
         % Generate genuine P-code so native resolution sees an executable target.
         source = fullfile(testCase.Root, 'guard_packed.m');
         pcode(source, '-inplace')
         delete(source)
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = report.ReportedPaths;
         expected = "guard_pcaller.m";
         testCase.verifyEqual(returned, expected)
         site = testCase.site(report, 'guard_packed');
         returned = [site.Status, string(endsWith(site.Resolution, '.p'))];
         expected = ["tracked", "true"];
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = true;
         testCase.verifyEqual(returned, expected)
      end

      function reportsIgnoredResolvedHelper(testCase)
         %REPORTSIGNOREDRESOLVEDHELPER A local path must not hide missing Git input.
         testCase.write('.gitignore', "guard_ignored.m");
         testCase.write('guard_uses_ignored.m', [ ...
            "function y=guard_uses_ignored(x)"; "y=guard_ignored(x);"; "end"]);
         testCase.write('guard_ignored.m', [ ...
            "function y=guard_ignored(x)"; "y=x;"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         site = testCase.site(report, 'guard_ignored');
         returned = [site.Status, string(report.GuardPassed)];
         expected = ["untracked", "false"];
         testCase.verifyEqual(returned, expected)
         returned = report.ReportedPaths;
         expected = "guard_uses_ignored.m";
         testCase.verifyEqual(returned, expected)
      end

      function localDefinitionsBeatExcludedNames(testCase)
         %LOCALDEFINITIONSBEATEXCLUDEDNAMES Protect the cell2md false-positive case.
         testCase.write('.gitignore', "setargs.m");
         testCase.write('setargs.m', [ ...
            "function y=setargs(x)"; "error('Never call this file.');"; "end"]);
         testCase.write('guard_local.m', [ ...
            "function y=guard_local(x)"; "y=setargs(x);"; ...
            "localhelp hello"; "end"; ...
            "function y=setargs(x)"; "y=x;"; "end"; ...
            "function localhelp(varargin)"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = [testCase.site(report, 'setargs').Status, ...
            testCase.site(report, 'localhelp').Status, string(report.GuardPassed)];
         expected = ["local", "local", "true"];
         testCase.verifyEqual(returned, expected)
      end

      function variableAccessIsNotAMissingFunction(testCase)
         %VARIABLEACCESSISNOTAMISSINGFUNCTION Preserve the indexing/handle limit.
         testCase.write('guard_index.m', [ ...
            "function y=guard_index(rxy)"; "y=rxy(1);"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         site = testCase.site(report, 'rxy');
         returned = [site.Kind, site.Status];
         expected = ["SUBSCR", "runtime-dependent"];
         testCase.verifyEqual(returned, expected)
         returned = site.Resolution;
         expected = "";
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = true;
         testCase.verifyEqual(returned, expected)
      end

      function multilineLocalDeclarationRemainsVisible(testCase)
         %MULTILINELOCALDECLARATIONREMAINSVISIBLE Parse signatures as MATLAB does.
         testCase.write('guard_multiline.m', [ ...
            "function y=guard_multiline(x)"; "y=parseargs(x);"; "end"; ...
            "function [y, z] = ..."; "   parseargs(x)"; ...
            "y=x; z=x;"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = testCase.site(report, 'parseargs').Status;
         expected = "local";
         testCase.verifyEqual(returned, expected)
      end

      function privateAndPackagePathsKeepTheirIdentity(testCase)
         %PRIVATEANDPACKAGEPATHSKEEPTHEIRIDENTITY Prevent basename-only resolution.
         testCase.write('guard_scopes.m', [ ...
            "function y=guard_scopes(x)"; ...
            "y=guard_helper(x)+guardscope.guard_helper(x);"; "end"]);
         testCase.write('private/guard_helper.m', [ ...
            "function y=guard_helper(x)"; "y=x+1;"; "end"]);
         testCase.write('+guardscope/guard_helper.m', [ ...
            "function y=guard_helper(x)"; "y=x+2;"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         private = testCase.site(report, 'guard_helper');
         package = testCase.site(report, 'guardscope.guard_helper');
         returned = [private.Status, package.Status];
         expected = ["tracked", "tracked"];
         testCase.verifyEqual(returned, expected)
         returned = [endsWith(private.Resolution, '/private/guard_helper.m'), ...
            endsWith(package.Resolution, '/+guardscope/guard_helper.m')];
         expected = [true, true];
         testCase.verifyEqual(returned, expected)
      end

      function nestedFunctionDoesNotEscapeItsParent(testCase)
         %NESTEDFUNCTIONDOESNOTESCAPEITSPARENT Keep inaccessible definitions unresolved.
         testCase.write('guard_nested.m', [ ...
            "function y=guard_nested(x)"; "y=inner(x);"; ...
            " function z=inner(q)"; " z=q;"; " end"; "end"; ...
            "function y=other(x)"; "y=inner(x);"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         sites = report.Inputs.Sites;
         selected = sites(string({sites.Target}) == "inner");
         returned = string({selected.Status});
         expected = ["local", "unresolved-scope"];
         testCase.verifyEqual(returned, expected)
      end

      function classMethodIsNotAFileLocalFunction(testCase)
         %CLASSMETHODISNOTAFILELOCALFUNCTION A method name alone cannot prove dispatch.
         testCase.write('GuardFixtureClass.m', [ ...
            "classdef GuardFixtureClass"; "methods"; ...
            "function y=guard_method(~,x)"; "y=x;"; "end"; "end"; "end"; ...
            "function y=localCaller(x)"; "y=guard_method(x);"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         site = testCase.site(report, 'guard_method');
         returned = [site.Status, string(report.GuardPassed)];
         expected = ["unresolved-name", "false"];
         testCase.verifyEqual(returned, expected)
      end

      function dynamicOperationsRemainExplicit(testCase)
         %DYNAMICOPERATIONSREMAINEXPLICIT Do not confuse literal handles with names.
         testCase.write('guard_dynamic.m', [ ...
            "function y=guard_dynamic(name,obj,x)"; ...
            "h=@sin;"; "f=str2func(name);"; "y=feval(name,x);"; ...
            "eval(name);"; "obj.method(x);"; "y=h(x)+f(x);"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = [testCase.site(report, 'sin').Status, ...
            testCase.site(report, 'str2func').Status, ...
            testCase.site(report, 'feval').Status, ...
            testCase.site(report, 'eval').Status, ...
            testCase.site(report, 'obj.method').Status];
         expected = ["matlab", "dynamic", "dynamic", "dynamic", ...
            "runtime-dependent"];
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = false;
         testCase.verifyEqual(returned, expected)
      end

      function invalidAndDeletedInputsRemainInTheReport(testCase)
         %INVALIDANDDELETEDINPUTSREMAININTHEREPORT Failed inputs must not disappear.
         testCase.write('guard_invalid.m', "function y=guard_invalid(");
         testCase.write('guard_deleted.m', [ ...
            "function y=guard_deleted"; "y=1;"; "end"]);
         testCase.git("git add --all");
         delete(fullfile(testCase.Root, 'guard_deleted.m'))
         report = testCase.analyze();
         returned = report.ReportedPaths;
         expected = ["guard_deleted.m"; "guard_invalid.m"];
         testCase.verifyEqual(returned, expected)
         returned = [report.InputsAccountedFor, report.GuardPassed];
         expected = [true, false];
         testCase.verifyEqual(returned, expected)
         returned = string({report.Inputs.ParserState});
         expected = ["failed", "failed"];
         testCase.verifyEqual(returned, expected)
      end

      function literalMissingProvidersRemainNamedObligations(testCase)
         %LITERALMISSINGPROVIDERSREMAINNAMEDOBLIGATIONS Expose names inside dispatch calls.
         testCase.write('guard_literals.m', [ ...
            "function y=guard_literals(x)"; ...
            "y=feval('guard_missing_feval',x);"; ...
            "h=str2func(""guard_missing_handle"");"; ...
            "y=builtin('guard_missing_builtin',x);"; ...
            "run('guard_missing_script.m');"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = [testCase.site(report, 'guard_missing_feval').Status, ...
            testCase.site(report, 'guard_missing_handle').Status, ...
            testCase.site(report, 'guard_missing_builtin').Status, ...
            testCase.site(report, 'guard_missing_script.m').Status];
         expected = repmat("unresolved-name", 1, 4);
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = false;
         testCase.verifyEqual(returned, expected)
      end

      function literalProvidersUseRealBindings(testCase)
         %LITERALPROVIDERSUSEREALBINDINGS Resolve functions, scripts and builtin targets.
         testCase.write('guard_known_literals.m', [ ...
            "function y=guard_known_literals(x)"; ...
            "y=feval('guard_literal_function',x);"; ...
            "h=str2func('guard_literal_handle');"; ...
            "y=builtin('sin',x);"; "run('guard_literal_script.m');"; "end"]);
         testCase.write('guard_literal_function.m', [ ...
            "function y=guard_literal_function(x)"; "y=x;"; "end"]);
         testCase.write('guard_literal_handle.m', [ ...
            "function y=guard_literal_handle(x)"; "y=x;"; "end"]);
         testCase.write('guard_literal_script.m', "answer=1;");
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = [testCase.site(report, 'guard_literal_function').Status, ...
            testCase.site(report, 'guard_literal_handle').Status, ...
            testCase.site(report, 'sin').Status, ...
            testCase.site(report, 'guard_literal_script.m').Status];
         expected = ["tracked", "tracked", "matlab", "tracked"];
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = true;
         testCase.verifyEqual(returned, expected)
      end

      function localFevalDoesNotInterpretAProviderName(testCase)
         %LOCALFEVALDOESNOTINTERPRETAPROVIDERNAME Bind locals before builtin dispatch rules.
         testCase.write('guard_local_dispatch.m', [ ...
            "function y=guard_local_dispatch"; ...
            "y=feval('guard_literal_is_only_data');"; "end"; ...
            "function y=feval(x)"; "y=x;"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = testCase.site(report, 'feval').Status;
         expected = "local";
         testCase.verifyEqual(returned, expected)
         returned = string({report.Inputs.Sites.Target});
         expected = "feval";
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = true;
         testCase.verifyEqual(returned, expected)
      end

      function literalDispatchRetainsLocalScope(testCase)
         %LITERALDISPATCHRETAINSLOCALSCOPE Preserve native feval and str2func lexical lookup.
         testCase.write('guard_local_providers.m', [ ...
            "function y=guard_local_providers(x)"; ...
            "y=feval('guard_local_call',x);"; ...
            "h=str2func('guard_local_handle');"; "y=h(y);"; ...
            "y=feval(@guard_local_named_handle,y);"; "end"; ...
            "function y=guard_local_call(x)"; "y=x;"; "end"; ...
            "function y=guard_local_handle(x)"; "y=x;"; "end"; ...
            "function y=guard_local_named_handle(x)"; "y=x;"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = [testCase.site(report, 'guard_local_call').Status, ...
            testCase.site(report, 'guard_local_handle').Status, ...
            testCase.site(report, 'guard_local_named_handle').Status];
         expected = ["local", "local", "local"];
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = true;
         testCase.verifyEqual(returned, expected)
      end

      function runtimeBoundariesRemainVisibleWithoutWaivers(testCase)
         %RUNTIMEBOUNDARIESREMAINVISIBLEWITHOUTWAIVERS Report input dispatch without missing-file claims.
         testCase.write('guard_runtime.m', [ ...
            "function y=guard_runtime(obj,h,a)"; ...
            "y=obj.method(1)+h(1)+a(1);"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = string({report.Inputs.Sites.Status});
         expected = repmat("runtime-dependent", 1, 3);
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = true;
         testCase.verifyEqual(returned, expected)
      end

      function ownedDebtStaysVisibleAndStaleHashesFail(testCase)
         %OWNEDDEBTSTAYSVISIBLEANDSTALEHASHESFAIL Bind ownership to unchanged source.
         testCase.write('guard_owned.m', [ ...
            "function y=guard_owned(x)"; "y=guard_missing(x);"; "end"]);
         testCase.git("git add --all");
         % This SHA-256 is calculated independently from the literal UTF-8 fixture.
         entry = testCase.disposition('guard_owned.m', ...
            'bb4e4d144812bd6cb59d1995d057ced8399aeb6a3582feab013e7924c9e4e640', ...
            'guard_missing', 'known-debt');
         file = testCase.writeDispositions(entry);
         report = testCase.analyze(file);
         site = testCase.site(report, 'guard_missing');
         returned = [site.Status, site.ObservedStatus, site.Owner, ...
            string(report.GuardPassed)];
         expected = ["owned-debt", "unresolved-name", "fixture-1", "true"];
         testCase.verifyEqual(returned, expected)

         % Even a harmless source change invalidates the old site receipt.
         testCase.write('guard_owned.m', [ ...
            "function y=guard_owned(x)"; "y=guard_missing(x);"; ...
            "% Changed fixture source."; "end"]);
         report = testCase.analyze(file);
         returned = [report.GuardPassed, isempty(report.DispositionErrors)];
         expected = [false, false];
         testCase.verifyEqual(returned, expected)
      end

      function mixedDispositionsPreserveEachContract(testCase)
         % Different optional fields must not discard otherwise valid owners.
         testCase.write('guard_debt.m', [ ...
            "function y=guard_debt(x)"; "y=guard_missing_debt(x);"; "end"]);
         testCase.write('guard_optional.m', [ ...
            "function y=guard_optional(x)"; ...
            "y=guard_optional_provider(x);"; "end"]);
         testCase.git("git add --all");
         debt = testCase.disposition('guard_debt.m', ...
            'c891c1400e000eb9323c90804064e8f6b7431abed64134bb13263968543f9249', ...
            'guard_missing_debt', 'known-debt');
         optional = testCase.disposition('guard_optional.m', ...
            '500b046f454af562667488ee60b71db64d5eac012c33a24c81efebb003f10f64', ...
            'guard_optional_provider', 'optional');
         optional.Condition = 'The caller selects the optional provider.';
         optional.AbsenceBehavior = 'The unavailable provider raises an error.';
         document = struct('SchemaVersion', 1);
         document.Dispositions = {debt, optional};
         file = fullfile(testCase.Root, 'mixed-dispositions.json');
         writelines(jsonencode(document), file)
         report = testCase.analyze(file);
         first = testCase.site(report, 'guard_missing_debt');
         second = testCase.site(report, 'guard_optional_provider');
         returned = [first.Status, second.Status, string(report.GuardPassed)];
         expected = ["owned-debt", "declared-optional", "true"];
         testCase.verifyEqual(returned, expected)
         testCase.verifyEmpty(report.DispositionErrors)

         % A malformed optional entry still fails without losing the valid debt.
         document.Dispositions{2} = rmfield(optional, 'AbsenceBehavior');
         writelines(jsonencode(document), file)
         report = testCase.analyze(file);
         first = testCase.site(report, 'guard_missing_debt');
         returned = [first.Status, string(report.GuardPassed)];
         expected = ["owned-debt", "false"];
         testCase.verifyEqual(returned, expected)
         testCase.verifyNotEmpty(report.DispositionErrors)
      end

      function optionalAbsenceRequiresItsCondition(testCase)
         %OPTIONALABSENCEREQUIRESITSCONDITION Preserve optional dependency metadata.
         testCase.write('guard_optional.m', [ ...
            "function y=guard_optional(x)"; ...
            "y=guard_optional_provider(x);"; "end"]);
         testCase.git("git add --all");
         % The hash binds this separate literal fixture, not the checker's result.
         entry = testCase.disposition('guard_optional.m', ...
            '500b046f454af562667488ee60b71db64d5eac012c33a24c81efebb003f10f64', ...
            'guard_optional_provider', 'optional');
         file = testCase.writeDispositions(entry);
         report = testCase.analyze(file);
         returned = report.GuardPassed;
         expected = false;
         testCase.verifyEqual(returned, expected)

         % Required fields describe the selected optional branch's absent provider.
         entry.Condition = 'The caller explicitly selects this optional provider.';
         entry.AbsenceBehavior = 'The caller raises its documented unavailable-provider error.';
         file = testCase.writeDispositions(entry);
         report = testCase.analyze(file);
         site = testCase.site(report, 'guard_optional_provider');
         returned = [site.Status, string(report.GuardPassed)];
         expected = ["declared-optional", "true"];
         testCase.verifyEqual(returned, expected)
      end
   end

   methods (Test)
      function nativeBuiltinDescriptionsAreNotFilePaths(testCase)
         %NATIVEBUILTINDESCRIPTIONSARENOTFILEPATHS Recognize installed MATLAB providers.
         testCase.write('guard_native.m', [ ...
            "function y=guard_native(x)"; ...
            "p=inputParser; addParameter(p,'Name',1); parse(p);"; ...
            "e=MException('fixture:unused','not executed');"; ...
            "y=matches(string(getenv('PATH')),x);"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         names = ["inputParser", "addParameter", "parse", "MException", ...
            "matches", "string", "getenv"];
         returned = strings(size(names));
         for k = 1:numel(names)
            site = testCase.site(report, names(k));
            returned(k) = site.Status;
         end
         % These documented MATLAB entry points supply an independent provider oracle.
         expected = repmat("matlab", size(names));
         testCase.verifyEqual(returned, expected)
         returned = exist('getenv', 'builtin');
         expected = 5;
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = true;
         testCase.verifyEqual(returned, expected)
      end

      function importsRespectTheirFunctionScope(testCase)
         %IMPORTSRESPECTTHEIRFUNCTIONSCOPE Resolve imported classes without leaking them.
         testCase.write('guard_import.m', [ ...
            "function y=guard_import"; ...
            "import matlab.unittest.fixtures.PathFixture"; ...
            "y=PathFixture(tempdir);"; "end"; ...
            "function y=separate"; "y=PathFixture(tempdir);"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         sites = report.Inputs.Sites;
         sites = sites(string({sites.Target}) == "PathFixture");
         returned = string({sites.Status});
         expected = ["matlab", "unresolved-name"];
         testCase.verifyEqual(returned, expected)
         returned = sites(1).Resolution;
         expected = string(which('matlab.unittest.fixtures.PathFixture'));
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = false;
         testCase.verifyEqual(returned, expected)
      end

      function wildcardImportsResolveQualifiedMethods(testCase)
         %WILDCARDIMPORTSRESOLVEQUALIFIEDMETHODS Preserve class identity in static calls.
         testCase.write('guard_wildcard.m', [ ...
            "function y=guard_wildcard"; "import matlab.unittest.*"; ...
            "y=TestSuite.fromFolder('not-executed');"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         site = testCase.site(report, 'TestSuite.fromFolder');
         returned = site.Status;
         expected = "matlab";
         testCase.verifyEqual(returned, expected)
         returned = site.Resolution;
         expected = string(which('matlab.unittest.TestSuite.fromFolder'));
         testCase.verifyEqual(returned, expected)
      end

      function compoundTargetsAndAnonymousInputsRemainStatic(testCase)
         %COMPOUNDTARGETSANDANONYMOUSINPUTSREMAINSTATIC Never evaluate analyzed expressions.
         testCase.write('guard_compound.m', [ ...
            "function y=guard_compound(items)"; ...
            "y=items{1}.value(1);"; ...
            "y=guard_explode().value(1);"; ...
            "y=cellfun(@(item) item(1),items);"; "end"; ...
            "function y=guard_explode"; ...
            "error('guard:Executed','The checker executed analyzed source.');"; ...
            "y=[];"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = [report.Inputs.ParserState, report.Inputs.BindingState];
         expected = ["parsed", "analyzed"];
         testCase.verifyEqual(returned, expected)
         sites = report.Inputs.Sites;
         selected = contains(string({sites.Target}), "items{") | ...
            contains(string({sites.Target}), "guard_explode()") | ...
            string({sites.Target}) == "item";
         returned = string({sites(selected).Status});
         testCase.verifyNotEmpty(returned)
         expected = repmat("runtime-dependent", size(returned));
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = true;
         testCase.verifyEqual(returned, expected)
      end

      function javaDescriptionsRemainUnresolvedBindings(testCase)
         %JAVADESCRIPTIONSREMAINUNRESOLVEDBINDINGS A description does not prove provenance.
         testCase.write('guard_java.m', [ ...
            "function y=guard_java"; "y=java.io.File('not-executed');"; ...
            "y=location;"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         site = testCase.site(report, 'java.io.File');
         returned = site.Status;
         expected = "unresolved-binding";
         testCase.verifyEqual(returned, expected)
         returned = site.Resolution;
         expected = string(which('java.io.File'));
         testCase.verifyEqual(returned, expected)
         site = testCase.site(report, 'location');
         returned = ismember(site.Status, ["unresolved-name", "unresolved-binding"]);
         expected = true;
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = false;
         testCase.verifyEqual(returned, expected)
      end

      function qualifiedBareCallsKeepTheCompleteTarget(testCase)
         %QUALIFIEDBARECALLSKEEPTHECOMPLETETARGET Preserve commandless names.
         testCase.write('guard_bare.m', [ ...
            "function y=guard_bare"; "fixturepkg.real;"; ...
            "y=fixturepkg.real();"; "fixturepkg.missing;"; ...
            "value=struct('field', 1);"; "y=value.field;"; "end"]);
         testCase.write('+fixturepkg/real.m', [ ...
            "function y=real"; "y=1;"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         sites = vertcat(report.Inputs.Sites);
         selected = string({sites.Target}) == "fixturepkg.real";
         returned = string({sites(selected).Status});
         expected = ["tracked", "tracked"];
         testCase.verifyEqual(returned, expected)
         returned = any(string({sites.Target}) == "fixturepkg");
         expected = false;
         testCase.verifyEqual(returned, expected)
         site = testCase.site(report, 'fixturepkg.missing');
         returned = site.Status;
         expected = "unresolved-name";
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = false;
         testCase.verifyEqual(returned, expected)
      end

      function ownConstantsDoNotHideMissingMembersOrMethods(testCase)
         %OWNCONSTANTSDONOTHIDEMISSINGMEMBERSORMETHODS Keep class data distinct.
         testCase.write('GuardConstantFixture.m', [ ...
            "classdef GuardConstantFixture < handle"; ...
            "properties (Constant)"; "Values=[1 2];"; ...
            "Callback=@sin;"; "end"; ...
            "properties (Constant=false)"; "Ordinary"; "end"; ...
            "methods (Static)"; ...
            "function y=real"; "y=7;"; "end"; ...
            "function y=exercise"; ...
            "a=GuardConstantFixture.Values(1);"; ...
            "b=GuardConstantFixture.Callback(0);"; ...
            "c=GuardConstantFixture.Missing(1);"; ...
            "d=GuardConstantFixture.real();"; ...
            "e=GuardConstantFixture.Ordinary(1);"; ...
            "y=a+b+c+d+e;"; "end"; "end"; "end"]);
         testCase.git("git add --all");
         report = testCase.analyze();

         % Both an array and a stored handle are runtime values, not providers.
         for target = ["GuardConstantFixture.Values", ...
               "GuardConstantFixture.Callback"]
            site = testCase.site(report, target);
            returned = site.Status;
            expected = "runtime-dependent";
            testCase.verifyEqual(returned, expected)
         end

         % Missing members and an actual static method must remain named sites.
         for target = ["GuardConstantFixture.Missing", ...
               "GuardConstantFixture.real", "GuardConstantFixture.Ordinary"]
            site = testCase.site(report, target);
            returned = site.Status == "runtime-dependent";
            expected = false;
            testCase.verifyEqual(returned, expected)
         end
         site = testCase.site(report, "GuardConstantFixture.Missing");
         returned = site.Status;
         expected = "unresolved-name";
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = false;
         testCase.verifyEqual(returned, expected)
      end

      function runtimeContractsKeepTheirNativeEvidence(testCase)
         %RUNTIMECONTRACTSKEEPTHEIRNATIVEEVIDENCE Bind known runtime boundaries.
         testCase.write('guard_java.m', [ ...
            "function y=guard_java"; "y=java.io.File('not-executed');"; "end"]);
         testCase.write('guard_generated.m', [ ...
            "function y=guard_generated(x)"; ...
            "y=generated_fixture.marker(x);"; "end"]);
         testCase.git("git add --all");
         % Hashes and site coordinates come from these literal fixture bytes.
         java = testCase.disposition('guard_java.m', ...
            'fb0e5649726f29afe7b0ad8630c89b0461d7ff8cb383b1443fa48026a04b5829', ...
            'java.io.File', 'intentional-dynamic');
         java.Kind = 'SUBSCR';
         java.Column = 10;
         java.Reason = 'The caller requires the runtime Java File class.';
         generated = testCase.disposition('guard_generated.m', ...
            '734036a3f95e98c4a89fe7890d50afa4cd4b4fc83a2e873a465ccf3d2b584854', ...
            'generated_fixture.marker', 'intentional-dynamic');
         generated.Kind = 'SUBSCR';
         generated.Column = 20;
         generated.Reason = 'A consumer supplies this fixture before execution.';
         file = testCase.writeDispositions([java, generated]);
         report = testCase.analyze(file);
         site = testCase.site(report, 'java.io.File');
         returned = [site.Status, site.ObservedStatus, site.Resolution];
         expected = ["declared-dynamic", "unresolved-binding", ...
            string(which('java.io.File'))];
         testCase.verifyEqual(returned, expected)
         site = testCase.site(report, 'generated_fixture.marker');
         returned = [site.Status, site.ObservedStatus, site.Owner];
         expected = ["declared-dynamic", "unresolved-name", "fixture-1"];
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = true;
         testCase.verifyEqual(returned, expected)
      end

      function runtimeContractCannotWaiveAmbiguousProviders(testCase)
         %RUNTIMECONTRACTCANNOTWAIVEAMBIGUOUSPROVIDERS Keep real ambiguity failing.
         testCase.write('guard_ambiguous.m', [ ...
            "function y=guard_ambiguous(x)"; ...
            "y=a.same(x)+b.same(x)+same(x);"; "end"]);
         testCase.write('+a/same.m', ["function y=same(x)"; "y=x;"; "end"]);
         testCase.write('+b/same.m', ["function y=same(x)"; "y=x;"; "end"]);
         testCase.git("git add --all");
         entry = testCase.disposition('guard_ambiguous.m', ...
            'da9e728d24c1291b1239b8709783d0486839edcf62ffe0db3f95c6a45f025120', ...
            'same', 'intentional-dynamic');
         entry.Column = 23;
         file = testCase.writeDispositions(entry);
         report = testCase.analyze(file);
         site = testCase.site(report, 'same');
         returned = site.Status;
         expected = "unresolved-binding";
         testCase.verifyEqual(returned, expected)
         returned = [report.GuardPassed, isempty(report.DispositionErrors)];
         expected = [false, false];
         testCase.verifyEqual(returned, expected)
      end

      function syntaxFailureDoesNotPretendBindingRan(testCase)
         %SYNTAXFAILUREDOESNOTPRETENDBINDINGRAN Keep the failed analysis phase explicit.
         testCase.write('guard_syntax.m', ["function y=guard_syntax("; "y=1;"]);
         testCase.git("git add --all");
         report = testCase.analyze();
         returned = [report.Inputs.ParserState, report.Inputs.BindingState];
         expected = ["failed", "not-attempted"];
         testCase.verifyEqual(returned, expected)
         returned = report.GuardPassed;
         expected = false;
         testCase.verifyEqual(returned, expected)
      end
   end

   methods (Access = private)
      function write(testCase, relative, lines)
         %WRITE Create source only beneath this method's owned fixture root.
         filename = fullfile(testCase.Root, relative);
         folder = fileparts(filename);
         if ~isfolder(folder)
            mkdir(folder)
         end
         writelines(lines, filename)
      end

      function git(testCase, command)
         %GIT Use fixed commands in the disposable index, restoring the caller.
         saved = pwd;
         cleanup = onCleanup(@() cd(saved));
         cd(testCase.Root)
         [status, message] = system(command);
         expected = 0;
         testCase.assertEqual(status, expected, message)
         clear cleanup
      end

      function report = analyze(testCase, dispositions)
         %ANALYZE Resolve fixture folders with the actual MATLAB analyzer.
         arguments
            testCase
            dispositions (1, 1) string = ""
         end
         import matlab.unittest.fixtures.PathFixture
         testCase.applyFixture(PathFixture(testCase.Root, ...
            'IncludingSubfolders', true));
         report = checkTrackedCallers(testCase.Root, ...
            DispositionsFile=dispositions);
      end

      function site = site(testCase, report, target)
         %SITE Require one independently named call site in the fixture report.
         sites = vertcat(report.Inputs.Sites);
         selected = string({sites.Target}) == string(target);
         returned = nnz(selected);
         expected = 1;
         testCase.assertEqual(returned, expected, jsonencode(report))
         site = sites(selected);
      end

      function entry = disposition(~, caller, hash, target, type)
         %DISPOSITION Describe the known second-line fixture call without parsing it.
         entry = struct('Caller', caller, 'SourceSha256', hash, ...
            'Line', 2, 'Column', 3, 'Kind', 'CALL', 'Target', target, ...
            'Type', type, 'Reason', 'Independently specified fixture disposition.', ...
            'Owner', 'fixture-1');
      end

      function filename = writeDispositions(testCase, entry)
         %WRITEDISPOSITIONS Keep test metadata outside the product checkout.
         filename = fullfile(testCase.Root, 'dispositions.json');
         document = struct('SchemaVersion', 1, 'Dispositions', entry);
         writelines(jsonencode(document), filename)
      end
   end
end
