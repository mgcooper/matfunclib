function added = bootstrapfunctionpath(functionpath)
   %BOOTSTRAPFUNCTIONPATH Put matfunclib on the path before manager needs it.
   %
   % manager depends on matfunclib and bootstraps the path on startup, so it
   % needs matfunclib on path. manager declares matfunclib as a dependency,
   % matfunclib does not depend on manager.
   %
   % No arguments block and no string types, because mconfig must run under
   % Octave and without depending on matfunclib before it's on the path. Every
   % function called here is a MATLAB built-in or a manager function.

   added = {};
   % Existing commands repair native-close bootstrap loss without resetting
   % configuration. Callable helpers from another checkout do not prove repair.
   if nargin == 0
      functionpath = getenv('MATLAB_FUNCTION_PATH');
      if isempty(functionpath)
         functionpath = fileparts(fileparts(mfilename('fullpath')));
         if ~isfolder(fullfile(functionpath, 'liblogic')) || ...
               ~isfolder(fullfile(functionpath, 'libsys'))
            functionpath = fullfile(functionpath, 'matfunclib');
         end
      end
   end

   % Error if matfunclib is missing.
   if ~isfolder(functionpath)
      error('matfunclib:manager:mconfig:missingFunctionPath', ...
         ['matfunclib is not at %s. manager needs it on the path at ' ...
         'boot. Put matfunclib there, or point HOME at the tree that ' ...
         'holds it.'], functionpath);
   end

   % Check every selected folder: surviving helpers cannot prove full availability.
   subpaths = strsplit(genpath(functionpath), pathsep);
   subpaths = subpaths(~cellfun('isempty', subpaths));

   % Remove hidden folders added by genpath (.git etc.) The check only covers
   % subfolders of functionpath, because the checkout itself can sit under a dot
   % folder such as /Users/x/.local/share/matfunclib. Testing the entire
   % absolute path would reject every entry.
   hidden = cellfun(@(f) ishiddenpath(f, functionpath), subpaths);
   subpaths = subpaths(~hidden);

   % Ignore paths Octave cannot load (some matfunclib functions shadow Octave
   % built-ins and some fail to parse). octaveignorepaths lists all known cases
   % and is shared with startup.m and funclibpath.
   if exist('OCTAVE_VERSION', 'builtin') > 0
      ignorepaths = octaveignorepaths();

      for n = 1:numel(ignorepaths)

         % Ignore the folder itself and everything under it. The second check
         % ensures that a path whose name starts with the ignored one (e.g.
         % liblogic/ifelseHelpers for ifelse) is not dropped, which a plain
         % strncmp would drop.
         ignored = strcmp(subpaths, ignorepaths{n}) | ...
            strncmp(subpaths, [ignorepaths{n} filesep], ...
            numel(ignorepaths{n}) + 1);
         subpaths = subpaths(~ignored);
      end

      % Use the resolved name of a symlinked checkout. Octave's path stores
      % that name and moves a folder re-added through the link to the end,
      % so the path test below needs it. octaveignorepaths uses the
      % unresolved name, so this step comes after the filter. MATLAB leaves a
      % folder re-added through a link in place, so it needs no step.
      resolved = canonicalize_file_name(functionpath);
      subpaths = cellfun(@(f) [resolved f(numel(functionpath) + 1:end)], ...
         subpaths, 'UniformOutput', false);
   end

   % Add only the folders not already on the path. addpath moves a folder that
   % is already on the path to the end, and mgetenv calls mconfig whenever a
   % variable is unset, so adding every folder would reorder the path each time.
   before = strsplit(path(), pathsep);
   subpaths = subpaths(~ismember(subpaths, before));
   if isempty(subpaths)
      return
   end

   % Use '-end' so matfunclib never shadows a MATLAB built-in.
   addpath(strjoin(subpaths, pathsep), '-end');
   current = strsplit(path(), pathsep);
   added = current(~ismember(current, before));
   if ~isempty(added)
      % The manager's existing runtime dependency is a separate session reason.
      % Record actual additions, not aliases that addpath left in place.
      request = struct('root', functionpath, 'paths', {added}, 'before', {before});
      if exist('depledger', 'file') == 0
         % mconfig also supports the minimal entry path containing manager/ alone.
         % Its own bookkeeping helper is a manager dependency, not a library hook.
         addpath(fullfile(fileparts(mfilename('fullpath')), 'util'), '-end');
      end
      depledger('infrastructure', ['infrastructure:manager:' functionpath], request);
   end
end

function tf = ishiddenpath(folder, root)
   %ISHIDDENPATH True when FOLDER lies under a dot folder below ROOT.
   %
   % Only the part below ROOT is checked, so a checkout under a dot folder under
   % ROOT is not removed (e.g. /Users/x/.local/share/matfunclib). Check path
   % components rather than each substring so a folder like "v1.2" is not
   % dropped but an actual dotfolder like ".git" is dropped.
   relative = folder;
   if strncmp(folder, root, numel(root))
      relative = folder(numel(root) + 1:end);
   end
   parts = strsplit(relative, filesep);
   tf = any(~cellfun('isempty', parts) & strncmp(parts, '.', 1));
end
