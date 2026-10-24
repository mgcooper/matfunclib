function varargout = depledger(op, owner, kind, name)
   %DEPLEDGER Track session paths, environment values and their owners.
   %
   %  depledger('record', owner, kind, name) records that resolving OWNER
   %  activated the dependency NAME of KIND ('project' or 'toolbox').
   %
   %  entries = depledger('list', owner) returns OWNER's entries, newest
   %  first (the reverse of activation order, which is teardown order), as
   %  a struct array with fields kind and name. Returns an empty struct
   %  array with those fields when OWNER has no entries.
   %
   %  depledger('clear', owner) forgets OWNER's entries.
   %
   % acquire/release track direct, working and dependency reasons separately.
   % A resource stays available until its last owner releases it. Repeated
   % acquisition repairs missing paths using the cached safe Setup selection.
   % adopt records a reason without moving paths already in the session.
   % infrastructure keeps sibling-library paths available after Project close.
   % The record/list/clear operations above retain legacy transition receipts.
   % Release preserves paths and environment values the user changed. State is
   % persistent only for this MATLAB session; it is not written to a registry.
   %
   % Written in Octave-compatible style (no arguments block); part of the
   % manifest layer, which must run under Octave per the DesignSpec.
   %
   % See also: resolveprojectdeps, workon, workoff

   narginchk(2, 4)
   persistent ledger session
   if isempty(ledger)
      ledger = struct('owner', {}, 'kind', {}, 'name', {});
   end
   if isempty(session)
      session = emptysession();
   end

   op = char(op);
   % Owner keys are case-insensitive, matching every manager registry
   % lookup (getprjidx, findtbentry, validatestring), so a project
   % activated as 'ALPHA' tears down under its canonical 'alpha'.
   owner = lower(char(owner));

   switch op
      case 'validate'
         % Preflight includes existing independent owners and the whole graph.
         validateenvironment(session, owner, kind);

      case 'validateTransition'
         % A working switch replaces only its prior working reason. Independent
         % direct or dependency owners must still reject conflicting settings.
         prospective = session;
         prospective.owners = prospective.owners( ...
            ~strcmpi({prospective.owners.id}, char(name)));
         validateenvironment(prospective, owner, kind);

      case {'acquire', 'adopt'}
         % Failed entry restores only effects this acquisition just introduced.
         validateenvironment(session, owner, kind);
         before = session;
         oldpath = path;
         requested = declaredvalues(kind);
         envkeys = fieldnames(requested);
         envprior = cellfun(@getenv, envkeys, 'UniformOutput', false);
         % A later Setup failure must also undo newly applied toolbox flags.
         toolboxes = kind(strcmp({kind.kind}, 'toolbox'));
         priorflags = false(1, numel(toolboxes));
         if ~isempty(toolboxes)
            directory = readtbdirectory(gettbdirectorypath());
            for k = 1:numel(toolboxes)
               index = findtbentry(directory, toolboxes(k).name);
               priorflags(k) = directory.active(index);
            end
         end
         repaired = {};
         if nargin == 4
            repaired = name;
         end
         try
            session = acquire(session, owner, kind, repaired, strcmp(op, 'adopt'));
         catch failure
            for k = 1:numel(envkeys)
               if strcmp(getenv(envkeys{k}), requested.(envkeys{k}))
                  setenv(envkeys{k}, envprior{k});
               end
            end
            path(oldpath);
            session = before;
            for k = find(~priorflags)
               marktoolbox(toolboxes(k).name, false);
            end
            rethrow(failure)
         end

      case 'infrastructure'
         % Bootstrap owns only the folders it actually introduced. A project
         % release must not remove the manager's separate sibling dependency.
         request = kind;
         options = struct('pathloc', '-end', 'except', {{}}, ...
            'explicitPaths', false, 'runsetup', false, ...
            'bootstrapPaths', {request.paths}, 'bootstrapBefore', {request.before});
         key = ['infrastructure:' request.root];
         resource = find(strcmp({session.resources.key}, key), 1);
         if ~isempty(resource)
            options.bootstrapPaths = unique([ ...
               session.resources(resource).candidates request.paths], 'stable');
         end
         node = struct('key', key, 'kind', 'infrastructure', ...
            'name', 'manager sibling bootstrap', 'root', request.root, ...
            'options', options, 'environment', struct());
         current = pathparts();
         for k = 1:numel(session.paths)
            row = session.paths(k);
            if any(strcmp(request.paths, row.folder)) || ...
                  unchangedposition(request.before, row.applied, row.folder)
               session.paths(k).applied = current;
            end
         end
         session = acquire(session, owner, node, {}, true);

      case 'release'
         varargout{1} = any(strcmp({session.owners.id}, owner));
         before = session;
         try
            session.owners = session.owners(~strcmp({session.owners.id}, owner));
            session = releaseunused(session);
         catch failure
            % Keep retryable ownership if a supported release step fails.
            session = before;
            rethrow(failure)
         end

      case 'owns'
         varargout{1} = any(strcmp({session.owners.id}, owner));

      case 'snapshot'
         varargout{1} = session;
         % A user may have edited an owned key before a working transition.
         varargout{1}.environmentCurrent = cellfun(@getenv, ...
            {session.environment.key}, 'UniformOutput', false);

      case 'restore'
         % Restore manager contributions without promising arbitrary hook rollback.
         previous = kind;
         missing = ~ismember({previous.resources.key}, {session.resources.key});
         session.resources = [session.resources previous.resources(missing)];
         session.owners = previous.owners;
         session = releaseunused(session);
         for k = 1:numel(previous.environment)
            row = previous.environment(k);
            index = find(strcmp({session.environment.key}, row.key), 1);
            applied = row.prior;
            if ~isempty(index)
               applied = session.environment(index).applied;
            end
            % Restore only a value the failed transition still owns. Hook edits
            % survive; the prior owner keeps its bookkeeping for later release.
            current = getenv(row.key);
            if strcmp(current, applied)
               setenv(row.key, previous.environmentCurrent{k});
            elseif ~strcmp(current, previous.environmentCurrent{k})
               warning('matfunclib:depledger:environmentChanged', ...
                  'Preserving an intervening environment edit for %s.', row.key);
            end
            if isempty(index)
               session.environment(end+1) = row;
            else
               session.environment(index).applied = row.applied;
            end
         end
         for k = 1:numel(previous.owners)
            session = acquire(session, previous.owners(k).id, ...
               previous.owners(k).nodes);
         end
         % Reacquisition repairs availability; retain each original prior value
         % so the eventual final release still undoes the original contribution.
         for k = 1:numel(previous.paths)
            index = find(strcmp({session.paths.folder}, previous.paths(k).folder), 1);
            if ~isempty(index)
               session.paths(index).prior = previous.paths(k).prior;
            end
         end
         for k = 1:numel(previous.environment)
            index = find(strcmp({session.environment.key}, previous.environment(k).key), 1);
            if ~isempty(index)
               session.environment(index).prior = previous.environment(k).prior;
            end
         end

      case 'record'
         narginchk(4, 4)
         kind = char(kind);
         if ~any(strcmp(kind, {'project', 'toolbox'}))
            error('matfunclib:depledger:badKind', ...
               'kind must be ''project'' or ''toolbox'', got ''%s''.', kind);
         end
         ledger(end+1) = struct( ...
            'owner', owner, 'kind', kind, 'name', char(name));

      case 'list'
         mine = strcmp({ledger.owner}, owner);
         entries = rmfield(ledger(mine), 'owner');
         varargout{1} = entries(end:-1:1);

      case 'clear'
         ledger = ledger(~strcmp({ledger.owner}, owner));

      otherwise
         error('matfunclib:depledger:badOp', ...
            'op must be ''record'', ''list'', or ''clear'', got ''%s''.', op);
   end
end

function session = emptysession
   %EMPTYSESSION All lifecycle state belongs to this existing session ledger.
   session.owners = struct('id', {}, 'nodes', {});
   session.resources = struct('key', {}, 'candidates', {}, 'node', {});
   session.paths = struct('folder', {}, 'prior', {}, 'applied', {});
   session.environment = struct('key', {}, 'prior', {}, 'applied', {});
end

function validateenvironment(session, owner, nodes)
   %VALIDATEENVIRONMENT Equal declarations share; conflicts precede all effects.
   owners = session.owners(~strcmp({session.owners.id}, owner));
   groups = cell(numel(owners)+1, 1);
   groups{1} = nodes(:);
   for k = 1:numel(owners)
      groups{k+1} = owners(k).nodes(:);
   end
   allnodes = vertcat(groups{:});
   declared = struct();
   for k = 1:numel(allnodes)
      values = allnodes(k).environment;
      keys = fieldnames(values);
      for n = 1:numel(keys)
         key = keys{n};
         if isfield(declared, key) && ~strcmp(declared.(key), values.(key))
            error('matfunclib:depledger:environmentConflict', ...
               'Independent activation owners request conflicting values for %s.', key);
         end
         declared.(key) = values.(key);
      end
   end
end

function session = acquire(session, owner, nodes, repaired, adoptOnly)
   %ACQUIRE Cache safe selection, retaining explicit requests on later repairs.
   previous = find(strcmp({session.owners.id}, owner), 1);
   if nargin < 4
      repaired = {};
   end
   if nargin < 5
      adoptOnly = false;
   end
   if ~isempty(previous) && ~isempty(nodes) && ...
         ~isempty(session.owners(previous).nodes) && ...
         ~strcmp(session.owners(previous).nodes(end).key, nodes(end).key)
      % A registry can rebind a name; it must not reuse an old folder's request.
      session.owners(previous) = [];
      session = releaseunused(session);
      previous = [];
   end
   for k = 1:numel(nodes)
      if ~isempty(previous) && ~nodes(k).options.explicitPaths && ...
            ~strcmp(nodes(k).kind, 'infrastructure')
         oldnodes = session.owners(previous).nodes;
         old = find(strcmp({oldnodes.key}, nodes(k).key), 1);
         if ~isempty(old)
            nodes(k).options = oldnodes(old).options;
         end
      end
   end
   if isempty(previous)
      session.owners(end+1) = struct('id', owner, 'nodes', nodes);
   else
      session.owners(previous).nodes = nodes;
   end
   % New or explicitly revised requests select order; repeats only repair loss.
   for k = 1:numel(nodes)
      % Earlier postorder nodes supply paths and values needed by this Setup.
      resource = find(strcmp({session.resources.key}, nodes(k).key), 1);
      if isempty(resource)
         candidates = selectpaths(nodes(k));
         session.resources(end+1) = struct('key', nodes(k).key, ...
            'candidates', {candidates}, 'node', nodes(k));
      elseif strcmp(nodes(k).kind, 'infrastructure')
         session.resources(resource).candidates = nodes(k).options.bootstrapPaths;
      end
      folders = nodepaths(session, nodes(k));
      prior = pathparts();
      for n = 1:numel(folders)
         folder = folders{n};
         row = find(strcmp({session.paths.folder}, folder), 1);
         if isempty(row)
            baseline = prior;
            if strcmp(nodes(k).kind, 'infrastructure')
               baseline = nodes(k).options.bootstrapBefore;
            end
            session.paths(end+1) = struct('folder', folder, ...
               'prior', {baseline}, 'applied', {prior});
         end
      end
      current = pathparts();
      missing = folders(~ismember(folders, current));
      if (~adoptOnly && isempty(previous)) || nodes(k).options.explicitPaths || ...
            any(ismember(folders, repaired))
         add = folders;
      else
         add = missing;
      end
      if ~isempty(add)
         prior = pathparts();
         tracking = arrayfun(@(row) unchangedposition(prior, ...
            row.applied, row.folder), session.paths);
         % Refresh package lookup without clearing user variables or handles.
         addpath(strjoin(add, pathsep), nodes(k).options.pathloc);
         applied = path;
         rmpath(strjoin(add, pathsep));
         path(applied);
         tracking = tracking | ismember({session.paths.folder}, add);
         rows = find(tracking);
         appliedparts = pathparts();
         for n = 1:numel(rows)
            session.paths(rows(n)).applied = appliedparts;
         end
      end
      values = nodes(k).environment;
      keys = fieldnames(values);
      for n = 1:numel(keys)
         key = keys{n};
         index = find(strcmp({session.environment.key}, key), 1);
         if isempty(index)
            session.environment(end+1) = struct('key', key, ...
               'prior', getenv(key), 'applied', values.(key));
            setenv(key, values.(key));
         elseif ~strcmp(session.environment(index).applied, values.(key))
            if ~strcmp(getenv(key), session.environment(index).applied)
               error('matfunclib:depledger:environmentChanged', ...
                  'Cannot replace an intervening user value for %s.', key);
            end
            setenv(key, values.(key));
            session.environment(index).applied = values.(key);
         end
      end
      if strcmp(nodes(k).kind, 'toolbox')
         marktoolbox(nodes(k).name, true);
      end
   end
   session = releaseunused(session);
end

function folders = nodepaths(session, node)
   %NODEPATHS Apply each owner's exclusions to the cached safe setup selection.
   resource = strcmp({session.resources.key}, node.key);
   folders = session.resources(resource).candidates;
   keep = true(size(folders));
   for k = 1:numel(node.options.except)
      keep = keep & cellfun(@(x) isempty(strfind(x, ...
         node.options.except{k})), folders);
   end
   folders = folders(keep);
end

function session = releaseunused(session)
   %RELEASEUNUSED Remove only unowned contributions, preserving user/native edits.
   count = sum(arrayfun(@(x) numel(x.nodes), session.owners));
   pathgroups = cell(count, 1);
   keys = cell(count, 1);
   envgroups = cell(count, 1);
   index = 0;
   for k = 1:numel(session.owners)
      nodes = session.owners(k).nodes;
      for n = 1:numel(nodes)
         index = index + 1;
         pathgroups{index} = nodepaths(session, nodes(n));
         keys{index} = nodes(n).key;
         envgroups{index} = fieldnames(nodes(n).environment);
      end
   end
   wanted = [pathgroups{:}];
   envkeys = vertcat(envgroups{:});
   if isempty(wanted)
      wanted = {};
   end
   if isempty(envkeys)
      envkeys = {};
   end
   unused = ~ismember({session.paths.folder}, wanted);
   native = struct('roots', {{}}, 'folders', {{}});
   changed = false(size(session.paths));
   if any(unused)
      native = nativepaths();
      changed = pathchanges(session.paths, pathparts(), native);
   end
   for k = numel(session.paths):-1:1
      row = session.paths(k);
      if ~unused(k)
         continue
      end
      current = pathparts();
      if any(strcmp(current, row.folder)) && ~nativeowns(row.folder, native)
         if ~changed(k)
            % Rebuild from the current path, never restore an old full snapshot.
            current = current(~strcmp(current, row.folder));
            if any(strcmp(row.prior, row.folder))
               current = restoreposition(current, row.prior, row.folder);
            end
            path(strjoin(current, pathsep));
         else
            warning('matfunclib:depledger:pathChanged', ...
               'Preserving an intervening path edit for %s.', row.folder);
         end
      end
      session.paths(k) = [];
   end
   for k = numel(session.environment):-1:1
      row = session.environment(k);
      if ~any(strcmp(envkeys, row.key))
         if strcmp(getenv(row.key), row.applied)
            setenv(row.key, row.prior);
         else
            warning('matfunclib:depledger:environmentChanged', ...
               'Preserving an intervening environment edit for %s.', row.key);
         end
         session.environment(k) = [];
      end
   end
   keep = ismember({session.resources.key}, keys);
   for k = find(~keep)
      node = session.resources(k).node;
      if strcmp(node.kind, 'toolbox')
         marktoolbox(node.name, any(strcmp(pathparts(), node.root)));
      end
   end
   session.resources = session.resources(keep);
end

function folders = selectpaths(node)
   %SELECTPATHS Safe setup selects paths once, without changing working state.
   if strcmp(node.kind, 'infrastructure')
      folders = node.options.bootstrapPaths;
      return
   end
   before = path;
   names = {'MATLAB_ACTIVE_PROJECT', 'MATLAB_ACTIVE_PROJECT_PATH', ...
      'MATLAB_ACTIVE_PROJECT_DATA_PATH'};
   values = cellfun(@getenv, names, 'UniformOutput', false);
   guard = onCleanup(@() restoreselection(before, names, values));
   ran = false;
   hassetup = isfile(fullfile(node.root, 'Setup.m')) || ...
      isfile(fullfile(node.root, 'setup.m'));
   if strcmp(node.kind, 'project') && node.options.runsetup && hassetup
      [ok, ran] = configureproject(node.root, 'Setup', ...
         'userhooks', false, 'resetpaths', true);
      if ran && ~ok
         error('matfunclib:activate:setupFailed', ...
            'Activation-safe setup failed for %s.', node.name);
      end
   end
   if ran
      current = pathparts();
      folders = current(cellfun(@(x) underroot(x, node.root), current));
   else
      folders = strsplit(genpath(node.root), pathsep);
      folders = folders(~cellfun(@isempty, folders));
      % Default discovery ignores descendant repository state; an ordinary dot
      % in a parent or versioned folder name does not hide callable code.
      keep = true(size(folders));
      for k = 1:numel(folders)
         parts = strsplit(folders{k}(numel(node.root)+1:end), filesep);
         keep(k) = ~any(strncmp(parts, '.', 1) | strcmp(parts, 'CVS'));
      end
      folders = folders(keep);
   end
   if isoctave
      % Preserve the compatibility fence when a project owns paths
      % that the sibling bootstrap already excludes under Octave.
      ignored = octaveignorepaths();
      for k = 1:numel(ignored)
         keep = ~strcmp(folders, ignored{k}) & ...
            ~strncmp(folders, [ignored{k} filesep], numel(ignored{k})+1);
         folders = folders(keep);
      end
   end
   clear guard
end

function restoreselection(before, names, values)
   %RESTORESELECTION Setup cannot select the manager's working project.
   path(before);
   for k = 1:numel(names)
      setenv(names{k}, values{k});
   end
end

function current = pathparts
   %PATHPARTS Keep path operations ordered and empty-entry free.
   current = strsplit(path, pathsep);
   current = current(~cellfun(@isempty, current));
end

function tf = unchangedposition(current, applied, folder)
   %UNCHANGEDPOSITION Ignore unrelated insertions, detect moves across old peers.
   peers = intersect(current, applied, 'stable');
   expected = applied(ismember(applied, peers));
   before = find(strcmp(peers, folder), 1);
   after = find(strcmp(expected, folder), 1);
   tf = ~isempty(before) && isequal(before, after) && ...
      isequal(sort(peers(1:before-1)), sort(expected(1:after-1)));
end

function current = restoreposition(current, prior, folder)
   %RESTOREPOSITION Use surviving original neighbors, retaining newly added paths.
   index = find(strcmp(prior, folder), 1);
   following = prior(index+1:end);
   anchor = find(ismember(following, current), 1);
   if ~isempty(anchor)
      at = find(strcmp(current, following{anchor}), 1);
      current = [current(1:at-1) {folder} current(at:end)];
   else
      current{end+1} = folder;
   end
end

function native = nativepaths
   %NATIVEPATHS Capture native ownership once, including referenced startup paths.
   native = struct('roots', {{}}, 'folders', {{}});
   if ~isoctave
      project = matlab.project.currentProject;
      if ~isempty(project)
         references = project.listAllProjectReferences();
         projects = cell(numel(references)+1, 1);
         projects{1} = project;
         for k = 1:numel(references)
            projects{k+1} = references(k).Project;
         end
         roots = cell(size(projects));
         folders = cell(size(projects));
         for k = 1:numel(projects)
            if ~isempty(projects{k})
               roots{k} = char(projects{k}.RootFolder);
               entries = projects{k}.ProjectPath;
               folders{k} = {entries.File};
            end
         end
         native.roots = roots(~cellfun(@isempty, roots));
         native.folders = [folders{:}];
      end
   end
end

function tf = nativeowns(folder, native)
   %NATIVEOWNS Startup-added descendants remain external while native is open.
   tf = any(strcmp(native.folders, folder)) || ...
      any(cellfun(@(root) underroot(folder, root), native.roots));
end

function changed = pathchanges(rows, current, native)
   %PATHCHANGES Attribute clear moves before performing any release mutations.
   % Stable non-managed anchors identify a moved B without blaming unchanged D.
   % Remaining ambiguous moves within a managed block are preserved conservatively.
   folders = {rows.folder};
   stable = current(~ismember(current, folders));
   stable = stable(~cellfun(@(folder) nativeowns(folder, native), stable));
   moved = false(size(rows));
   for k = 1:numel(rows)
      peers = [stable {rows(k).folder}];
      before = rows(k).applied(ismember(rows(k).applied, peers));
      after = current(ismember(current, peers));
      moved(k) = ~unchangedposition(after, before, rows(k).folder);
   end
   changed = moved;
   excluded = folders(moved);
   external = current(cellfun(@(folder) nativeowns(folder, native), current));
   for k = find(~moved)
      ignore = [excluded external];
      ignore = ignore(~strcmp(ignore, rows(k).folder));
      before = rows(k).applied(~ismember(rows(k).applied, ignore));
      after = current(~ismember(current, ignore));
      changed(k) = ~unchangedposition(after, before, rows(k).folder);
   end
end

function tf = underroot(folder, root)
   %UNDERROOT Match directory boundaries rather than shared string prefixes.
   tf = strcmp(folder, root) || ...
      strncmp(folder, [root filesep], numel(root)+1);
end

function marktoolbox(name, active)
   %MARKTOOLBOX Retain the public registry flag alongside session ownership.
   directory = readtbdirectory(gettbdirectorypath());
   index = findtbentry(directory, name);
   if directory.active(index) ~= active
      directory.active(index) = active;
      writetbdirectory(directory);
   end
end

function values = declaredvalues(nodes)
   %DECLAREDVALUES Snapshot only the literal keys an acquisition may provision.
   values = struct();
   for k = 1:numel(nodes)
      keys = fieldnames(nodes(k).environment);
      for n = 1:numel(keys)
         values.(keys{n}) = nodes(k).environment.(keys{n});
      end
   end
end
