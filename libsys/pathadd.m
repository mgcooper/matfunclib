function varargout = pathadd(pathlist, addSubPaths, pathAppend, ignorePaths, opts)
   % PATHADD Add path(s) to matlab search path.
   %
   % This function adds specified paths to MATLAB's search path. By default,
   % it adds the current directory and all its subdirectories, ignoring
   % standard MATLAB special directories, hidden subfolders (including '.git',
   % '.svn', '.' and '..') and 'CVS'. Other dots in folder names remain valid.
   %
   % pathadd() % adds current directory and subdirectories
   %
   % Inputs:
   %
   % pathlist: char, cellstr, or string array of paths to add. Default is pwd().
   %
   % addSubPaths: logical indicating to add all sub-folders of each path in
   % pathlist or not. Default is true.
   %
   % pathAppend: char or string, '-begin' adds specified folders to the top of
   % the search path, '-end' adds them to the end. Default is '-end'.
   %
   % ignorePaths: char, cellstr, or string array of substring patterns to ignore.
   % Any generated path containing a supplied pattern will be removed. Paths are
   % generated using genpath, which ignores folders named private, folders that
   % begin with the @ character (class folders), folders that begin with the +
   % character (package folders), folders named resources, or subfolders within
   % any of these. Therefore these will be ignored by default. In addition,
   % hidden folders (including '.git', '.svn', '.' and '..') and 'CVS' are
   % ignored below each requested root. Hidden or dotted ancestors do not
   % exclude the requested root unless a supplied pattern matches them.
   %
   % See also: addpath, rmpath

   arguments
      pathlist (:,1) string = pwd()
      addSubPaths (1,1) logical = true
      pathAppend (1,1) string {mustBeMember(pathAppend, ["-end", "-begin"])} = "-end"
      ignorePaths (:, 1) string = ""
      opts.addpath (1,1) logical = true
      opts.rmpath (1,1) logical = false
      % option (1,1) string {mustBeMember(option, ["addpath", "rmpath"])} = "addpath"
   end

   % Temporarily turn off warnings about paths not already being on the path
   withwarnoff({'MATLAB:mpath:nameNonexistentOrNotADirectory', ...
      'MATLAB:rmpath:DirNotFound'});

   % Default exclusions use folder components; custom patterns stay unchanged.
   seps = {filesep};
   if ispc
      seps = {'/', '\'};
   end

   % Store the original path
   oldpath = path;

   for n = 1:numel(pathlist)

      % Generate all paths
      if addSubPaths

         % Generate a list of all sub-folders
         subpaths = strsplit(genpath(pathlist(n)), pathsep);

         % Match genpath's normalized descendant prefix; keep the explicit root.
         rootlength = strlength(fullfile(pathlist(n), ""));
         keepDefault = false(size(subpaths));
         keepDefault(1) = ~isempty(subpaths{1});
         for k = 2:numel(subpaths)
            names = strsplit(subpaths{k}(rootlength+1:end), seps);
            keepDefault(k) = ~isempty(subpaths{k}) ...
               && ~any(startsWith(names, '.') | strcmp(names, 'CVS'));
         end
         subpaths = subpaths(keepDefault);

         % Supplied patterns retain their full-path substring matching.
         keep = @(folders, ignore) cellfun('isempty', (strfind(folders, ignore)));

         for m = 1:numel(ignorePaths)
            subpaths = subpaths(keep(subpaths, ignorePaths(m)));
         end

         % An empty selection has no paths to add or remove.
         if isempty(subpaths)
            continue
         end

         % Rebuild the path string. Insert platform-specific path separator
         % between each path in the subpaths cell array, then join them
         % horizontally.
         subpaths = strcat(subpaths, pathsep);
         subpaths = horzcat(subpaths{:});

      else
         subpaths = pathlist(n);
      end

      % Add the paths to the start or end of the path designated by pathAppend
      if opts.rmpath == true
         rmpath(subpaths);
      else
         addpath(subpaths, pathAppend);
      end

      % switch option
      %    case "addpath"
      %       addpath(subpaths, pathAppend);
      %    case "rmpath"
      %       rmpath(subpaths);
      % end

   end

   if nargout == 1
      varargout{1} = oldpath;
   end
   % % Keep this around in case I need a version of this function that does not use
   % an arguments block.

   % % Set defaults
   % if nargin < 4 || isempty(ignore); ignore = {'.git','.svn'}; end
   % if nargin < 3 || isempty(pathloc); pathloc = '-end'; end
   % if nargin < 2 || isempty(addsubpaths); addsubpaths = true; end
   % if nargin < 1 || isempty(pathstr); pathstr = pwd(); end
   %
   % % Parse inputs
   % if ischar(ignore); ignore = {ignore}; end
   % if ischar(ignore); ignore = {ignore}; end

   % Notes:
   % % Use genpath b/c dir does not automatically ignore the @, +, resources, etc.
   % subpaths = dir(fullfile(pathstring, '**/*'));
   % subpaths = subpaths([subpaths.isdir]);
   % for n = 1:numel(ignorePaths)
   %    subpaths = subpaths(keep({subpaths.folder},ignorePaths(n)));
   %    subpaths = subpaths(keep({subpaths.name},ignorePaths(n)));
   % end
   %
   % % contains is not octave compatible, otherwise I would use this:
   % subpaths = subpaths(~contains({subpaths.folder},ignore));
   % subpaths = subpaths(~ismember({subpaths.name},ignorePaths));
   %
   % pathstring = fullfile({subpaths.folder}', {subpaths.name}');
end
