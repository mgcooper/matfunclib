function varargout = updatetbdirectory(option, varargin)
   %UPDATETBDIRECTORY Update toolbox directory paths and library assignments.
   %
   % TOOLBOXES = UPDATETBDIRECTORY('paths')
   %   Traverses the toolbox directory and checks if each source path exists.
   %   If the path is found at a different location (toolbox was moved), both
   %   source and library are updated in the returned table. Entries whose
   %   source cannot be found anywhere under MATLAB_TOOLBOX_PATH are marked
   %   'missing' in the returned table. A write keeps their recorded row.
   %
   % TOOLBOXES = UPDATETBDIRECTORY('paths', 'dryrun', true)  [default]
   %   Returns the updated table without writing to disk.
   %
   % TOOLBOXES = UPDATETBDIRECTORY('paths', 'dryrun', false)
   %   Writes the updated table to the canonical CSV. Entries whose source
   %   cannot be found keep their recorded source, and a warning lists
   %   them. The function never removes them. A folder that this session
   %   cannot reach (an unmounted volume, an unset MATLAB_TOOLBOX_PATH) is
   %   not a folder that is gone. Use rmtoolbox to remove an entry on
   %   purpose (audit MEDIUM 34).
   %
   % Unknown names in complete name-value pairs raise
   % matfunclib:updatetbdirectory:unknownOption before directory access.
   %
   % Filesystem layout assumed:
   %   MATLAB_TOOLBOX_PATH/
   %     <name>/            <- Zone 1: stand-alone toolbox   (library = name)
   %     libraries/
   %       <libname>/       <- Zone 2a: library folder entry  (library = libname)
   %         <name>/        <- Zone 2b: library toolbox       (library = libname)
   %
   % See also: buildtoolboxdirectory, addtoolbox, gettbsourcepath, rmtoolbox

   % PARSE INPUTS
   narginchk(1, 3)

   opts = struct('dryrun', true);
   if nargin > 1
      [~, pairs] = parseparampairs(varargin);
      opts = varargin2struct(pairs, Defaults = opts);
   end

   % Reject unsupported names before any directory access.
   assert(all(ismember(fieldnames(opts), {'dryrun'})), ...
      'matfunclib:updatetbdirectory:unknownOption', ...
      'The only supported name-value option is dryrun.');

   assert(strcmp(option, 'paths'), ...
      "Invalid option. The only available option is 'paths'.");

   % Read current toolbox directory (falls back to backup if CSV is corrupted).
   toolboxes = readtbdirectory(gettbdirectorypath());

   tbroot  = gettbsourcepath();             % MATLAB_TOOLBOX_PATH
   libroot = fullfile(tbroot, 'libraries'); % MATLAB_TOOLBOX_PATH/libraries

   allnames = string(toolboxes.name).';
   recorded = toolboxes(:, {'source', 'library'});

   for tbname = allnames

      % Current recorded source path (may be stale).
      tbpath = gettbsourcepath(tbname);

      % Derive the correct library and source path for this entry.
      [newpath, newlib] = resolveToolboxPath(tbname, tbpath, tbroot, libroot);

      toolboxes.library{allnames == tbname} = newlib;
      toolboxes.source{allnames == tbname}  = newpath;
   end

   % Write if not a dry run. Missing entries keep their recorded source
   % and library (resolveToolboxPath resets the library to the toolbox
   % name when it cannot find the folder). A folder this session cannot
   % reach is not gone, and rmtoolbox is the deliberate removal.
   if ~opts.dryrun
      missing = strcmp(toolboxes.source, 'missing');
      if any(missing)
         warning('matfunclib:updatetbdirectory:unreachable', ...
            ['updatetbdirectory: %d entries could not be found under %s ' ...
            'and keep their recorded source and library: %s'], ...
            nnz(missing), tbroot, strjoin(allnames(missing), ', '));
         toolboxes.source(missing) = recorded.source(missing);
         toolboxes.library(missing) = recorded.library(missing);
      end
      writetbdirectory(toolboxes);
   end

   if nargout > 0
      varargout{1} = toolboxes;
   end
end

% -------------------------------------------------------------------------
function [newpath, library] = resolveToolboxPath(tbname, tbpath, tbroot, libroot)
   %RESOLVETOOLBOXPATH Determine the correct source path and library for TBNAME.
   %
   % If the recorded path still exists, derive the library from its location:
   %   - parent == tbroot           -> stand-alone toolbox, library = tbname
   %   - parent == libroot          -> library folder entry, library = tbname
   %   - grandparent == libroot     -> library toolbox, library = parent name
   %
   % If the recorded path no longer exists, search the filesystem in order:
   %   1. Zone 1: tbroot/<tbname>
   %   2. Zone 2a: libroot/<tbname>
   %   3. Zone 2b: libroot/<any-lib>/<tbname>

   if isfolder(tbpath)
      % The path is valid. Classify it by location.
      parent      = fileparts(tbpath);
      grandparent = fileparts(parent);

      if strcmp(parent, tbroot)
         % Zone 1: stand-alone toolbox directly under MATLAB_TOOLBOX_PATH.
         library = char(tbname);
         newpath = tbpath;

      elseif strcmp(parent, libroot)
         % Zone 2a: library folder entry (the library root as a toolbox).
         library = char(tbname);
         newpath = tbpath;

      elseif strcmp(grandparent, libroot)
         % Zone 2b: toolbox nested inside a library folder.
         [~, library] = fileparts(parent);
         newpath = tbpath;

      else
         % The path exists outside the expected layout. Leave it as it is.
         library = char(tbname);
         newpath = tbpath;
      end

   else
      % The path does not exist. Search the filesystem.
      newpath = 'missing';
      library = char(tbname);

      % Check Zone 1: directly under MATLAB_TOOLBOX_PATH.
      candidate = fullfile(tbroot, tbname);
      if isfolder(candidate)
         newpath = candidate;
         library = char(tbname);
         return
      end

      % Check Zone 2a: library folder itself under libraries/.
      candidate = fullfile(libroot, tbname);
      if isfolder(candidate)
         newpath = candidate;
         library = char(tbname);
         return
      end

      % Check Zone 2b: toolbox inside any library folder.
      if isfolder(libroot)
         libFolders = dir(libroot);
         libFolders = libFolders([libFolders.isdir] & ...
            ~strcmp({libFolders.name}, '.') & ~strcmp({libFolders.name}, '..'));
         for k = 1:numel(libFolders)
            candidate = fullfile(libroot, libFolders(k).name, tbname);
            if isfolder(candidate)
               newpath  = candidate;
               library  = libFolders(k).name;
               return
            end
         end
      end
   end
end
