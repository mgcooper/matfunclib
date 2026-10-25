function manifest = readmanifest(projectfolder)
   %READMANIFEST Read and validate a project's mproject.toml manifest.
   %
   %  manifest = readmanifest(projectfolder)
   %
   % Returns a struct with fields:
   %   name      - char, the declared project name ('' when undeclared)
   %   projects  - cellstr of project dependency names (registry names)
   %   toolboxes - cellstr of toolbox dependency names (registry names)
   %   file      - char, full path of the manifest ('' when none exists)
   %
   % A missing mproject.toml is not an error: no manifest means no
   % declared dependencies, and the returned lists are empty. A manifest
   % that exists but does not follow the schema fails fast with an
   % identified error. Registry existence of the entries is checked at
   % resolution time (resolveprojectdeps), not here.
   %
   % Schema (see the DesignSpec, settled decision 3):
   %
   %   [project]
   %   name = "myproject"
   %
   %   [dependencies]
   %   projects  = ["exactremap", "activelayer"]
   %   toolboxes = ["b17"]
   %
   % Written in Octave-compatible style (no arguments block); the manifest
   % layer must parse under Octave per the DesignSpec.
   %
   % See also: readtoml, resolveprojectdeps

   narginchk(1, 1)
   projectfolder = char(projectfolder);

   manifest = struct('name', '', 'projects', {{}}, 'toolboxes', {{}}, ...
      'file', '', 'environment', struct());

   % A folder that does not exist is a caller defect (a stale registry
   % folder, a wrong root), not a project without a manifest. The empty
   % manifest is only for a folder that exists with no mproject.toml
   % (audit LOW 49).
   if ~isfolder(projectfolder)
      error('matfunclib:readmanifest:noSuchFolder', ...
         'readmanifest: project folder does not exist: %s', projectfolder);
   end
   tomlfile = fullfile(projectfolder, 'mproject.toml');
   if exist(tomlfile, 'file') ~= 2
      return
   end
   manifest.file = tomlfile;

   data = readtoml(tomlfile);

   % Only literal, explicitly declared keys may be owned during activation.
   if isfield(data, 'activation') && isfield(data.activation, 'environment')
      environment = data.activation.environment;
      keys = fieldnames(environment);
      reserved = {'MATLAB_ACTIVE_PROJECT', 'MATLAB_ACTIVE_PROJECT_PATH', ...
         'MATLAB_ACTIVE_PROJECT_DATA_PATH'};
      for k = 1:numel(keys)
         if any(strcmpi(keys{k}, reserved)) || ...
               ~ischar(environment.(keys{k}))
            error('matfunclib:readmanifest:badEnvironment', ...
               'Activation environment keys require literal text and must not select a working project.');
         end
      end
      manifest.environment = environment;
   end

   if isfield(data, 'project') && isfield(data.project, 'name')
      manifest.name = char(data.project.name);
   end

   if ~isfield(data, 'dependencies')
      return
   end
   deps = data.dependencies;

   % Reject unknown dependency types so a typo like "toolbox = [...]"
   % fails fast instead of declaring nothing.
   knownfields = {'projects', 'toolboxes'};
   extrafields = setdiff(fieldnames(deps), knownfields);
   if ~isempty(extrafields)
      error('matfunclib:readmanifest:unknownDependencyType', ...
         ['Unknown [dependencies] key "%s" in %s. Supported keys: ' ...
         'projects, toolboxes.'], extrafields{1}, tomlfile);
   end

   manifest.projects = getdeplist(deps, 'projects', tomlfile);
   manifest.toolboxes = getdeplist(deps, 'toolboxes', tomlfile);
end

%% Local functions
function list = getdeplist(deps, fieldname, tomlfile)
   if ~isfield(deps, fieldname)
      list = {};
      return
   end
   list = deps.(fieldname);
   % readtoml returns single-line string arrays as cellstr and a lone
   % string as char; normalize both to a cellstr row.
   if ischar(list)
      list = {list};
   end
   % Cell-of-char check (not iscellstr, whose analyzer message pushes the
   % string class; the manifest layer stays Octave-compatible).
   if ~iscell(list) || ~all(cellfun(@ischar, list))
      error('matfunclib:readmanifest:badDependencyList', ...
         '[dependencies] %s must be an array of strings in %s.', ...
         fieldname, tomlfile);
   end
   list = reshape(list, 1, []);
end
