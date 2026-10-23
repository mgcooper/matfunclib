function fullpath = projectpath(varargin)
   %PROJECTPATH Return the full path to the top-level project directory.
   %
   %  fullpath = projectpath() Returns the nearest ancestor with mproject.toml
   %  or both projectfile.m and buildfile.m. A standalone toolbox/ folder uses
   %  its parent when no project marker exists. Other layouts require a marker.
   %  Optional path components are appended with fullfile.
   %
   % See also: toolboxpath, buildpath

   % Explicit project markers support code folders at any depth or name.
   folder = toolboxpath();
   conventional = '';
   while true
      [parent, name] = fileparts(folder);
      if isfile(fullfile(folder, 'mproject.toml')) || ...
            (isfile(fullfile(folder, 'projectfile.m')) && ...
            isfile(fullfile(folder, 'buildfile.m')))
         fullpath = fullfile(folder, varargin{:});
         return
      end
      if isempty(conventional) && strcmp(name, 'toolbox')
         conventional = parent;
      end
      if strcmp(folder, parent)
         break
      end
      folder = parent;
   end

   % The conventional code-folder name keeps copied private helpers portable.
   if isempty(conventional)
      error('projectpath:projectNotFound', ...
         'No project marker or enclosing toolbox folder was found.')
   end
   fullpath = fullfile(conventional, varargin{:});
end
