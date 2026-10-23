function report = checkTrackedCallers(repositoryRoot, options)
   %CHECKTRACKEDCALLERS Account for tracked MATLAB inputs and unresolved calls.
   %
   % REPORT = CHECKTRACKEDCALLERS(ROOT) analyzes the Git index's MATLAB files.
   % Run from an isolated tracked checkout with its folders on the MATLAB path.
   % The checker reads source; it does not execute the analyzed functions.
   %
   % REPORT.Inputs records hashes, parser/analyzer states, dependencies and sites.
   % REPORT.GuardPassed requires complete accounting and no unclassified sites.
   % Owned debt remains in the report. Passing never means all runtime targets
   % are resolved. Input handles and object dispatch remain runtime-dependent
   % observations. Computed names require explicit dispositions. The experimental
   % mtree interface is release-bound.
   %
   % DispositionsFile selects a JSON file instead of ROOT/functools/
   % trackedCallerDispositions.json. Each entry binds a source hash and site.
   % An absent default file means no dispositions; an absent explicit file fails.

   arguments
      repositoryRoot (1, 1) string {mustBeFolder}
      options.DispositionsFile (1, 1) string = ""
   end

   % Git supplies the roster so ignored folders cannot widen the input scope.
   % Read bytes directly because system truncates output at Git's NUL separators.
   repositoryRoot = canonicalPath(repositoryRoot);
   argumentsList = java.util.ArrayList;
   command = {'git', 'ls-files', '-z'};
   for n = 1:numel(command)
      argumentsList.add(command{n});
   end
   builder = java.lang.ProcessBuilder(argumentsList);
   builder.directory(java.io.File(char(repositoryRoot)));
   builder.redirectErrorStream(true);
   process = builder.start();
   stream = process.getInputStream();
   bytes = stream.readAllBytes();
   status = process.waitFor();
   output = native2unicode(typecast(bytes, 'uint8').', 'UTF-8');
   if status ~= 0
      error('matfunclib:checkTrackedCallers:git', '%s', output)
   end
   tracked = sort(string(strsplit(output, char(0))));
   tracked = reshape(tracked(strlength(tracked) > 0), [], 1);
   trackedFiles = string(arrayfun( ...
      @(f) canonicalPath(fullfile(repositoryRoot, f)), tracked, ...
      'UniformOutput', false));
   % Parser inputs are source files; dependency membership also includes P-code/MEX.
   sourceFiles = endsWith(tracked, '.m');
   files = tracked(sourceFiles);
   absoluteFiles = trackedFiles(sourceFiles);

   % Allocate one result per input before analysis so failures retain their row.
   emptyInput = struct('Path', "", 'Sha256', "", 'ParserState', "pending", ...
      'AnalyzerState', "pending", 'BindingState', "not-attempted", ...
      'Dependencies', strings(0, 1), ...
      'Products', [], 'Sites', repmat(emptySite(), 0, 1), ...
      'Diagnostics', strings(0, 1), 'Seconds', 0);
   inputs = repmat(emptyInput, numel(files), 1);
   for n = 1:numel(files)
      started = tic;
      diagnostics = strings(3, 1);
      inputs(n).Path = files(n);
      filename = absoluteFiles(n);
      try
         inputs(n).Sha256 = hashFile(filename);
         tree = mtree(char(filename), '-file');
         if ~isnull(mtfind(tree, 'Kind', 'ERR'))
            error('matfunclib:checkTrackedCallers:syntax', ...
               'The parser rejected %s.', files(n))
         end
         inputs(n).ParserState = "parsed";
      catch exception
         inputs(n).ParserState = "failed";
         diagnostics(1) = exception.identifier + ": " + ...
            string(exception.message);
      end

      % Native analysis supplies resolved paths, including private/package files.
      try
         [dependencies, products] = ...
            matlab.codetools.requiredFilesAndProducts(char(filename), 'toponly');
         inputs(n).Dependencies = reshape(string(dependencies), [], 1);
         inputs(n).Products = products;
         inputs(n).AnalyzerState = "analyzed";
      catch exception
         inputs(n).AnalyzerState = "failed";
         diagnostics(2) = ...
            exception.identifier + ": " + string(exception.message);
      end

      % Parsing supplements native analysis; it must not turn omissions into proof.
      if inputs(n).ParserState == "parsed"
         try
            inputs(n).Sites = inspectSites(tree, filename, ...
               inputs(n).Dependencies, trackedFiles);
            inputs(n).BindingState = "analyzed";
         catch exception
            inputs(n).BindingState = "failed";
            diagnostics(3) = "Binding inspection failed: " + ...
               exception.identifier + ": " + string(exception.message);
         end
      end
      inputs(n).Diagnostics = diagnostics(strlength(diagnostics) > 0);
      inputs(n).Seconds = toc(started);
   end

   % Dispositions require current source and exact sites; stale entries fail.
   [inputs, dispositionErrors] = applyDispositions(inputs, repositoryRoot, ...
      options.DispositionsFile);
   reported = reshape(string({inputs.Path}), [], 1);
   accounted = ~isempty(files) && numel(unique(files)) == numel(files) && ...
      isequal(files, sort(reported));
   analysisPassed = all(string({inputs.ParserState}) == "parsed") && ...
      all(string({inputs.AnalyzerState}) == "analyzed") && ...
      all(string({inputs.BindingState}) == "analyzed");
   accepted = ["tracked", "matlab", "local", "indexing", "owned-debt", ...
      "runtime-dependent", "declared-dynamic", "declared-optional", ...
      "declared-external"];
   sites = [repmat(emptySite(), 0, 1); vertcat(inputs.Sites)];
   classified = all(ismember(string({sites.Status}), accepted));
   report = struct('RepositoryRoot', repositoryRoot, ...
      'MatlabRelease', string(version('-release')), ...
      'Parser', "mtree (experimental)", 'SearchPath', string(path), ...
      'WorkingDirectory', string(pwd), ...
      'TrackedPaths', tracked, ...
      'ExpectedPaths', files, 'ReportedPaths', reported, ...
      'InputsAccountedFor', accounted, 'Inputs', inputs, ...
      'DispositionErrors', dispositionErrors, ...
      'GuardPassed', accounted && analysisPassed && classified && ...
         isempty(dispositionErrors));
end

function sites = inspectSites(tree, filename, dependencies, trackedFiles)
   %INSPECTSITES Retain native node kinds and distinguish scope from file lookup.
   nodes = mtfind(tree, 'Kind', {'CALL', 'DCALL', 'SUBSCR', 'AT', 'DOTLP'});
   definitions = mtfind(tree, 'Kind', 'FUNCTION');
   imports = importDeclarations(tree);
   constants = ownClassConstants(tree);
   names = Fname(definitions);
   covered = null(tree);
   ids = indices(nodes);
   for id = ids
      node = select(tree, id);
      target = targetNode(node);
      covered = covered | Tree(target);
   end

   % Bare function identifiers include commandless calls and argument validators.
   bare = mtfind(tree, 'Isfun', true) - names - covered;
   nodes = nodes | bare;
   ids = indices(nodes);
   sites = repmat(emptySite(), numel(ids), 1);
   providers = repmat(emptySite(), numel(ids), 1);
   for n = 1:numel(ids)
      node = select(tree, ids(n));
      target = targetNode(node);
      site = emptySite();
      site.Kind = string(kind(node));
      site.Line = lineno(target);
      site.Column = charno(target);
      site.Target = string(tree2str(target));
      site.Reason = "Native parser site; target binding is unresolved.";
      base = target;
      while ~isnull(base) && iskind(base, 'DOT')
         base = Left(base);
      end

      % A variable can index data or invoke a handle; never call it a missing file.
      if site.Kind == "DOTLP" || ~isNamedTarget(target) || isnull(base) || ...
            ~isnull(mtfind(base, 'Isvar', true))
         site.Status = "runtime-dependent";
         site.Reason = "Indexing, handle invocation or object dispatch depends on runtime values.";
      elseif any(site.Target == constants)
         site.Status = "runtime-dependent";
         site.Resolution = filename;
         site.Reason = "A same-file Constant property supplies indexed data or a handle.";
      else
         [local, inaccessible] = localBinding(tree, node, site.Target);
         if local
            site.Status = "local";
            site.Resolution = filename;
            site.Reason = "A same-file function is visible from this function scope.";
         elseif inaccessible
            site.Status = "unresolved-scope";
            site.Reason = "A same-file definition exists outside the caller's function scope.";
         else
            [site, imported] = resolveImports(site, node, imports, dependencies, trackedFiles);
            if ~imported
               site = resolveNamedSite(site, dependencies, trackedFiles);
            end
         end
      end
      % Resolve the operation first so a local feval is not mistaken for dispatch.
      if site.Status == "matlab" && any(site.Target == ...
            ["eval", "evalin", "feval", "str2func", "builtin", "run"])
         [site, providers(n)] = inspectDispatch(node, site, tree, filename, ...
            dependencies, trackedFiles);
      end
      sites(n) = site;
   end
   sites = [sites; providers(strlength(string({providers.Kind})) > 0)];
end


function names = ownClassConstants(tree)
   %OWNCLASSCONSTANTS Read declared values without initializing the class.
   arguments
      tree (1, 1) mtree
   end
   declarations = mtfind(tree, 'Kind', 'EQUALS');
   attributes = mtfind(tree, 'Kind', 'ATTR');
   names = strings(count(declarations), 1);
   used = 0;
   for id = indices(declarations)
      declaration = select(tree, id);
      block = trueparent(declaration);
      if ~iskind(block, 'PROPERTIES') || ~iskind(Left(declaration), 'ID')
         continue
      end

      % Match only this properties block, not attributes in its next sibling.
      constant = false;
      for attributeId = indices(attributes)
         attribute = select(tree, attributeId);
         owner = trueparent(trueparent(attribute));
         if isequal(indices(owner), indices(block)) && ...
               string(tree2str(Left(attribute))) == "Constant"
            value = Right(attribute);
            constant = isnull(value) || ...
               (iskind(value, 'ID') && string(tree2str(value)) == "true");
            break
         end
      end
      if ~constant
         continue
      end

      % Cexpr is the name or a superclass expression; neither is evaluated.
      owner = trueparent(block);
      if ~iskind(owner, 'CLASSDEF')
         continue
      end
      name = Cexpr(owner);
      if iskind(name, 'LT')
         name = Left(name);
      end
      if iskind(name, 'ID')
         used = used + 1;
         names(used) = string(tree2str(name)) + "." + ...
            string(tree2str(Left(declaration)));
      end
   end
   names = names(1:used);
end

function imports = importDeclarations(tree)
   %IMPORTDECLARATIONS Read literal imports once instead of rescanning every call.
   declarations = mtfind(tree, 'Kind', {'CALL', 'DCALL'});
   imports = repmat(struct('Name', "", 'Scope', 0), count(wholetree(tree)), 1);
   used = 0;
   for id = indices(declarations)
      declaration = select(tree, id);
      operation = Left(declaration);
      if isnull(operation) || ~iskind(operation, 'ID') || string(tree2str(operation)) ~= "import"
         continue
      end
      declaredScopes = ancestorFunctions(declaration);
      scope = 0;
      if ~isempty(declaredScopes)
         scope = declaredScopes(1);
      end
      argument = Right(declaration);
      while ~isnull(argument)
         if ismember(string(kind(argument)), ["CHARVECTOR", "STRING"])
            used = used + 1;
            imports(used) = struct('Name', string(stringval(argument)), 'Scope', scope);
         end
         argument = Next(argument);
      end
   end
   imports = imports(1:used);
end

function [site, found] = resolveImports(site, call, imports, dependencies, trackedFiles)
   %RESOLVEIMPORTS Apply literal imports only in the function or script declaring them.
   candidates = strings(numel(imports), 1);
   explicit = false(size(candidates));
   used = 0;
   scopes = ancestorFunctions(call);
   scope = 0;
   if ~isempty(scopes)
      scope = scopes(1);
   end
   first = extractBefore(site.Target + ".", ".");
   for declaration = reshape(imports, 1, [])
      if declaration.Scope ~= scope
         continue
      end
      name = declaration.Name;
      parts = split(name, '.');
      wildcard = parts(end) == "*";
      valid = all(cellfun(@isvarname, cellstr(parts(1:end-wildcard))));
      if valid && wildcard
         used = used + 1;
         candidates(used) = extractBefore(name, strlength(name)) + site.Target;
      elseif valid && parts(end) == first
         used = used + 1;
         candidates(used) = name + extractAfter(site.Target, strlength(first));
         explicit(used) = true;
      end
   end

   % Explicit imports precede wildcard imports; ambiguous providers stay unresolved.
   candidates = candidates(1:used);
   explicit = explicit(1:used);
   if any(explicit)
      candidates = candidates(explicit);
   end
   candidates = unique(candidates);
   resolved = repmat(emptySite(), numel(candidates), 1);
   for n = 1:numel(candidates)
      query = site;
      query.Target = candidates(n);
      resolved(n) = resolveNamedSite(query, dependencies, trackedFiles);
   end
   matches = find(string({resolved.Status}) ~= "unresolved-name");
   found = ~isempty(matches) || any(explicit);
   if isscalar(matches)
      original = site.Target;
      site = resolved(matches);
      site.Reason = site.Reason + " Import provider: " + site.Target + ".";
      site.Target = original;
   elseif numel(matches) > 1
      site.Status = "unresolved-binding";
      site.Reason = "More than one scoped import supplies this target.";
   elseif found
      site.Status = "unresolved-name";
      site.Reason = "The explicit import has no native or tracked provider.";
   end
end

function result = isNamedTarget(node)
   %ISNAMEDTARGET Keep expressions out of which, which can evaluate their parts.
   if iskind(node, 'ID')
      result = isvarname(char(tree2str(node)));
   elseif iskind(node, 'DOT')
      result = isNamedTarget(Left(node)) && ...
         ismember(string(kind(Right(node))), ["ID", "FIELD"]) && ...
         isvarname(char(stringval(Right(node))));
   else
      result = false;
   end
end

function [site, provider] = inspectDispatch(node, site, tree, filename, dependencies, trackedFiles)
   %INSPECTDISPATCH Check literal provider names without evaluating expressions.
   provider = emptySite();
   site.Status = "dynamic";
   site.Reason = "This operation interprets a name or expression at runtime.";
   if ~ismember(site.Target, ["feval", "str2func", "builtin", "run"])
      return
   end
   argument = Right(node);
   % Named handles already have their own AT site and lexical binding check.
   if site.Target == "feval" && ~isnull(argument) && iskind(argument, 'AT')
      site.Status = "matlab";
      site.Reason = "The MATLAB operation uses a separately checked named function handle.";
      return
   end
   if isnull(argument) || ~ismember(string(kind(argument)), ["CHARVECTOR", "STRING"])
      return
   end

   % Decode only a native literal token; computed expressions retain their gate.
   token = char(tree2str(argument));
   name = string(strrep(token(2:end-1), [token(1), token(1)], token(1)));
   if strlength(name) == 0
      return
   end
   if site.Target ~= "run" && ...
         ~all(cellfun(@isvarname, cellstr(split(name, '.'))))
      return
   end
   if site.Target == "run"
      % A script query must remain a filename, never a MATLAB expression.
      [~, basename, extension] = fileparts(name);
      if ~isvarname(basename) || ~ismember(extension, ["", ".m"])
         return
      end
      if extension == ""
         name = name + ".m";
      end
   end
   provider.Kind = string(kind(argument));
   provider.Line = lineno(argument);
   provider.Column = charno(argument);
   provider.Target = name;

   % builtin bypasses ordinary overloads; Git membership cannot establish its target.
   if site.Target == "builtin"
      if exist(char(name), 'builtin') == 5
         provider.Status = "matlab";
         provider.Resolution = "built-in (" + name + ")";
         provider.Reason = "The recorded MATLAB installation supplies this builtin.";
      else
         provider.Status = "unresolved-name";
         provider.Reason = "No builtin with this literal name exists in the recorded installation.";
      end
   else
      [local, inaccessible] = localBinding(tree, node, name);
      lexical = ismember(site.Target, ["feval", "str2func"]);
      if lexical && local
         provider.Status = "local";
         provider.Resolution = filename;
         provider.Reason = "The literal provider is visible in the caller's function scope.";
      elseif lexical && inaccessible
         provider.Status = "unresolved-scope";
         provider.Reason = "The literal provider is outside the caller's function scope.";
      else
         provider = resolveNamedSite(provider, dependencies, trackedFiles);
      end
   end
   site.Status = "matlab";
   site.Reason = "The MATLAB operation has a separately checked literal provider name.";
end

function target = targetNode(node)
   %TARGETNODE Select the callable expression without including its arguments.
   if iskind(node, 'AT')
      target = Arg(node);
   elseif iskind(node, 'ID')
      target = node;
      % A commandless qualified call begins at an ID inside its DOT chain.
      parent = trueparent(target);
      while ~isnull(parent) && iskind(parent, 'DOT') && ...
            isequal(indices(Left(parent)), indices(target))
         target = parent;
         parent = trueparent(target);
      end
   else
      target = Left(node);
   end
   if isnull(target)
      error('matfunclib:checkTrackedCallers:unsupportedNode', ...
         'No target expression for native node %s.', kind(node))
   end
end

function [visible, inaccessible] = localBinding(tree, call, target)
   %LOCALBINDING Respect nested-function visibility rather than matching names alone.
   definitions = mtfind(tree, 'Kind', 'FUNCTION');
   ids = indices(definitions);
   scopes = ancestorFunctions(call);
   visible = false;
   inaccessible = false;
   for id = ids
      definition = select(tree, id);
      if string(tree2str(Fname(definition))) ~= target
         continue
      end
      parents = ancestorFunctions(trueparent(definition));
      if isempty(parents) && isClassMethod(definition)
         continue
      end
      if isempty(parents) || any(parents(1) == scopes)
         visible = true;
      else
         inaccessible = true;
      end
   end
end

function result = isClassMethod(definition)
   %ISCLASSMETHOD Method names require class dispatch, not file-local binding.
   result = false;
   node = trueparent(definition);
   while ~isnull(node)
      if iskind(node, 'CLASSDEF')
         result = true;
         return
      end
      node = trueparent(node);
   end
end

function ids = ancestorFunctions(node)
   %ANCESTORFUNCTIONS Keep lexical parent functions in nearest-first order.
   ids = zeros(1, 0);
   parents = cell(1, count(wholetree(node)));
   n = 0;
   while ~isnull(node)
      if iskind(node, 'FUNCTION')
         n = n + 1;
         parents{n} = indices(node);
      end
      node = trueparent(node);
   end
   if n > 0
      ids = [parents{1:n}];
   end
end

function site = resolveNamedSite(site, dependencies, trackedFiles)
   %RESOLVENAMEDSITE Use native dependency paths before broader path lookup.
   dependencyNames = string(arrayfun(@qualifiedName, dependencies, ...
      'UniformOutput', false));
   [~, basenames] = cellfun(@fileparts, cellstr(dependencies), ...
      'UniformOutput', false);
   basenames = string(basenames);
   matches = dependencies(dependencyNames == site.Target);
   if isempty(matches) && ~contains(site.Target, '.')
      matches = dependencies(basenames == site.Target);
   end
   if numel(matches) > 1
      site.Status = "unresolved-binding";
      site.Reason = "Native dependencies include multiple paths for this name.";
      return
   elseif isscalar(matches)
      resolved = canonicalPath(matches(1));
   else
      % -all retains the function binding when this helper has a same-name variable.
      resolved = string(which(char(site.Target), '-all'));
      resolved = resolved(resolved ~= "variable");
      if ~isempty(resolved)
         resolved = resolved(1);
      else
         resolved = "";
      end
   end

   % A missing name remains a candidate until source-bound evidence owns it.
   site.Resolution = resolved;
   if strlength(resolved) == 0
      site.Status = "unresolved-name";
      site.Reason = "No native dependency or current path binding identifies this name.";
   elseif resolved == "built-in" || startsWith(resolved, "built-in (") || ...
         endsWith(resolved, " is a built-in method") || ...
         startsWith(resolved, canonicalPath(matlabroot) + filesep)
      site.Status = "matlab";
      site.Reason = "The binding belongs to the recorded MATLAB installation.";
   elseif endsWith(resolved, " is a Java method")
      site.Status = "unresolved-binding";
      site.Reason = "Native lookup describes a Java method but does not establish its class provenance.";
   elseif any(canonicalPath(resolved) == trackedFiles)
      site.Status = "tracked";
      site.Reason = "The resolved file belongs to the Git tracked-file roster.";
   else
      site.Status = "untracked";
      site.Reason = "The resolved file is outside the Git tracked-file roster.";
   end
end

function name = qualifiedName(filename)
   %QUALIFIEDNAME Retain package and class qualifiers in dependency identities.
   [folder, name] = fileparts(filename);
   parts = split(string(folder), filesep);
   qualifiers = parts(startsWith(parts, '+') | startsWith(parts, '@'));
   if ~isempty(qualifiers)
      name = join([extractAfter(qualifiers, 1); string(name)], '.');
   end
   name = string(name);
end

function [inputs, errors] = applyDispositions(inputs, repositoryRoot, supplied)
   %APPLYDISPOSITIONS Reject stale, ambiguous or incomplete classifications.
   errors = strings(0, 1);
   filename = supplied;
   if strlength(filename) == 0
      filename = fullfile(repositoryRoot, 'functools', ...
         'trackedCallerDispositions.json');
      if ~isfile(filename)
         return
      end
   end
   try
      document = jsondecode(fileread(filename));
      if document.SchemaVersion ~= 1
         error('matfunclib:checkTrackedCallers:schema', 'Unsupported schema.')
      end
      entries = document.Dispositions;
      errorCells = cell(numel(entries), 1);
      for n = 1:numel(entries)
         try
            % Optional fields make jsondecode return cells for mixed entries.
            entry = entries(n);
            if iscell(entry)
               entry = entry{1};
            end
            inputs = applyOne(inputs, entry);
         catch exception
            errorCells{n} = string(exception.message);
         end
      end
      errors = string(errorCells(~cellfun(@isempty, errorCells)));
   catch exception
      errors = string(exception.identifier) + ": " + string(exception.message);
   end
end

function inputs = applyOne(inputs, entry)
   %APPLYONE Bind one review disposition to an unchanged caller and unique site.
   required = ["Caller", "SourceSha256", "Line", "Column", "Kind", ...
      "Target", "Type", "Reason", "Owner"];
   if ~all(isfield(entry, cellstr(required))) || ...
         strlength(string(entry.Reason)) == 0 || strlength(string(entry.Owner)) == 0
      error('matfunclib:checkTrackedCallers:disposition', ...
         'A disposition lacks required fields, reason or owner.')
   end
   row = find(string({inputs.Path}) == string(entry.Caller));
   if numel(row) ~= 1 || inputs(row).Sha256 ~= string(entry.SourceSha256)
      error('matfunclib:checkTrackedCallers:staleDisposition', ...
         'Stale or unknown caller: %s.', entry.Caller)
   end
   sites = inputs(row).Sites;
   index = find([sites.Line] == entry.Line & [sites.Column] == entry.Column & ...
      string({sites.Kind}) == string(entry.Kind) & ...
      string({sites.Target}) == string(entry.Target));
   if numel(index) ~= 1 || strlength(sites(index).Owner) > 0
      error('matfunclib:checkTrackedCallers:staleDisposition', ...
         'Stale, duplicate or ambiguous site in %s.', entry.Caller)
   end

   % Classifications preserve observed status and cannot waive parser failures.
   site = sites(index);
   site.ObservedStatus = site.Status;
   switch string(entry.Type)
      case "known-debt"
         allowed = ["unresolved-name", "untracked"];
         status = "owned-debt";
      case "intentional-dynamic"
         allowed = ["dynamic", "runtime-dependent", "unresolved-name"];
         % Java descriptors can name a runtime contract, but ambiguity cannot.
         if endsWith(site.Resolution, " is a Java method")
            allowed(end + 1) = "unresolved-binding";
         end
         status = "declared-dynamic";
      case "optional"
         allowed = ["dynamic", "runtime-dependent", "unresolved-name", "untracked"];
         status = "declared-optional";
         if ~all(isfield(entry, {'Condition', 'AbsenceBehavior'})) || ...
               strlength(string(entry.Condition)) == 0 || ...
               strlength(string(entry.AbsenceBehavior)) == 0
            error('matfunclib:checkTrackedCallers:optional', ...
               'Optional dependencies require a condition and absence behavior.')
         end
         site.Condition = string(entry.Condition);
         site.AbsenceBehavior = string(entry.AbsenceBehavior);
      case "external"
         allowed = "untracked";
         status = "declared-external";
      otherwise
         error('matfunclib:checkTrackedCallers:disposition', ...
            'Unknown disposition type: %s.', entry.Type)
   end
   if ~ismember(site.Status, allowed)
      error('matfunclib:checkTrackedCallers:disposition', ...
         'Disposition type does not match observed status in %s.', entry.Caller)
   end
   site.Status = status;
   site.Owner = string(entry.Owner);
   site.Reason = string(entry.Reason);
   inputs(row).Sites(index) = site;
end

function site = emptySite()
   %EMPTYSITE Keep uniform fields for native observations and later dispositions.
   site = struct('Line', 0, 'Column', 0, 'Kind', "", 'Target', "", ...
      'Resolution', "", 'Status', "unresolved", 'ObservedStatus', "", ...
      'Reason', "", 'Owner', "", 'Condition', "", 'AbsenceBehavior', "");
end

function value = canonicalPath(value)
   %CANONICALPATH Compare actual filesystem identities across macOS path aliases.
   file = java.io.File(char(value));
   value = string(file.getCanonicalPath());
end

function hash = hashFile(filename)
   %HASHFILE Bind observations to raw source bytes, including line endings.
   [fid, message] = fopen(filename, 'rb');
   if fid < 0
      error('matfunclib:checkTrackedCallers:read', '%s', message)
   end
   cleanup = onCleanup(@() fclose(fid));
   bytes = fread(fid, Inf, '*uint8');
   engine = java.security.MessageDigest.getInstance('SHA-256');
   engine.update(bytes);
   digest = typecast(engine.digest(), 'uint8');
   hash = string(lower(reshape(dec2hex(digest, 2).', 1, [])));
   clear cleanup
end
