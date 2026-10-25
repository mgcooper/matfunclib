function name = shippednamespace(root)
   %SHIPPEDNAMESPACE The +namespace folder under toolbox/, without the plus.
   %
   %    name = shippednamespace(root)
   %
   %  The function discovers the shipped namespace at run time, so stamped
   %  projects use identical root build files. Stamping renames the template's
   %  +tbx to the project's own name. ROOT is the project root folder
   %  (the folder holding buildfile.m).
   %
   % See also: buildfile, releasefile

   arguments
      root (1,1) string {mustBeFolder}
   end

   found = dir(fullfile(root, "toolbox", "+*"));
   found = found([found.isdir]);
   % Only tooling namespaces qualify; unrelated public packages may coexist.
   keep = arrayfun(@(entry) isfolder(fullfile( ...
      entry.folder, entry.name, '+internal')), found);
   found = found(keep);
   if isempty(found)
      error('shippednamespace:notFound', ...
         'No tooling namespace found under %s.', fullfile(root, 'toolbox'))
   end
   if numel(found) ~= 1
      error('shippednamespace:ambiguous', ...
         'More than one tooling namespace exists under %s.', ...
         fullfile(root, 'toolbox'))
   end
   name = string(erase(found(1).name, "+"));
end
