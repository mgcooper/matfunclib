function nodes = activationgraph(name, options, visiting)
   %ACTIVATIONGRAPH Validate a complete availability graph before mutation.
   % Resolve dependencies without workon, configuration, or registry writes.
   if nargin < 3
      visiting = cell(0, 2);
   end
   kind = 'toolbox';
   environment = struct();
   if options.asproject
      kind = 'project';
      projects = readprjdirectory();
      if ~any(getprjidx(name, projects))
         error('matfunclib:resolveprojectdeps:unknownProject', ...
            'Unregistered project dependency: %s.', name);
      end
      root = getprojectfolder(name);
      manifest = readmanifest(root);
      environment = manifest.environment;
   else
      toolboxes = readtbdirectory(gettbdirectorypath());
      if ~any(findtbentry(toolboxes, name))
         error('matfunclib:resolveprojectdeps:unknownToolbox', ...
            'Unregistered toolbox dependency: %s.', name);
      end
      root = gettbsourcepath(name);
   end
   if ~isfolder(root)
      error('matfunclib:activate:missingFolder', ...
         'Registered %s %s has no folder: %s.', kind, name, root);
   end
   % Resolve the physical folder so aliases share paths with separate owners.
   cleanup = withcd(root);
   root = pwd;
   if exist('OCTAVE_VERSION', 'builtin') > 0
      % Octave releases onCleanup on clear but does not support delete on it.
      clear cleanup
   else
      delete(cleanup);
   end
   key = [kind ':' root];
   if any(strcmp(visiting(:, 1), key))
      error('matfunclib:resolveprojectdeps:dependencyCycle', ...
         'Dependency cycle detected: %s.', ...
         strjoin([visiting(:, 2)' {char(name)}], ' -> '));
   end
   node = struct('key', key, 'kind', kind, 'name', char(name), ...
      'root', root, 'options', options, 'environment', environment);
   groups = {};
   if options.asproject
      % Postorder lets dependency paths exist before a project's safe setup.
      dependencies = {manifest.toolboxes, manifest.projects};
      groups = cell(numel(manifest.toolboxes)+numel(manifest.projects), 1);
      index = 0;
      for group = 1:2
         for k = 1:numel(dependencies{group})
            dependency = dependencies{group}{k};
            request = activationoptions(dependency, 'asproject', group == 2, ...
               'silent', true);
            children = activationgraph(dependency, request, ...
               [visiting; {key char(name)}]);
            index = index + 1;
            groups{index} = children(:);
         end
      end
   end
   nodes = [vertcat(groups{:}); node];
   % A diamond needs one resource per owner, while each owner retains its graph.
   [~, keep] = unique({nodes.key}, 'stable');
   nodes = nodes(keep);
end
