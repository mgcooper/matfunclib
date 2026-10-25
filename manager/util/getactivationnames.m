function names = getactivationnames
   %GETACTIVATIONNAMES Registered project and toolbox completion choices.
   % Keep completion independent of activation state and registry ordering.
   projects = readprjdirectory();
   if isoctave
      projectnames = {projects.name}';
   else
      projectnames = cellstr(projects.name);
   end
   toolboxes = cellstr(gettbnamelist);
   names = [projectnames(:); toolboxes(:)];
   [~, keep] = unique(cellfun(@lower, names, 'UniformOutput', false), 'stable');
   names = names(keep);
end
