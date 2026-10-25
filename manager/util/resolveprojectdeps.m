function resolveprojectdeps(projectname)
   %RESOLVEPROJECTDEPS Acquire declared dependencies as one independent reason.
   %
   % Validate transitive dependencies before effects. Repeated resolution
   % repairs its own paths; it never converts a dependency into a direct owner.
   % The legacy list view records newly available resources for diagnostics.
   % See also: teardownprojectdeps, depledger, readmanifest
   narginchk(1, 1)
   projectname = char(projectname);
   options = activationoptions(projectname, 'asproject', true, 'silent', true);
   nodes = activationgraph(projectname, options);
   nodes = nodes(1:end-1);
   owner = ['dependency:project:' lower(projectname)];
   % Capture prior availability before any transitive acquisition changes it.
   available = arrayfun(@(node) any(strcmp(strsplit(path, pathsep), ...
      node.root)), nodes);
   depledger('acquire', owner, nodes);
   depledger('clear', projectname);
   % Preserve the diagnostic transition ordering; ownership is held separately
   % in this same ledger and teardown releases the complete relation atomically.
   toolboxes = find(strcmp({nodes.kind}, 'toolbox'));
   projects = fliplr(find(strcmp({nodes.kind}, 'project')));
   for k = [toolboxes projects]
      if ~available(k)
         depledger('record', projectname, nodes(k).kind, nodes(k).name);
      end
   end
end
