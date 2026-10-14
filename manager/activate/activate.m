function varargout = activate(tbname, varargin)
   %ACTIVATE Add registered toolbox or project paths.
   %
   %  activate(TBNAME) activates toolbox TBNAME.
   %  activate(PROJNAME, 'asproject', true) puts checkout code first.
   %  Set 'pathloc', '-end' to append; 'except' skips matching folders.
   %  The 'goto' posthook changes the working folder. No Project is opened.
   %
   % See also: addtoolbox, isactive

   % PARSE INPUTS
   [tbname, except, pathloc, postset, silent, asproject] = parseinputs(...
      tbname, mfilename, varargin{:});

   % MAIN FUNCTION
   if asproject
      % Restore failed activations that replaced only part of the search path.
      oldpath = path;
      try
         tbxpath = getprojectfolder(tbname);
         % Refresh entries so cached namespace calls follow the requested order.
         % Bind the helper before a checkout can remove its own library paths.
         addpaths = @pathadd;
         addpaths(tbxpath, true, pathloc, except);
         newpath = path;
         addpaths(tbxpath, true, pathloc, except, 'rmpath', true);
         path(newpath);
         if strcmp(postset, "goto")
            cd(tbxpath);
         end
         printmessage(tbname, silent, except, asproject)
         success = true;
         if nargout == 1
            varargout{1} = success;
         end
         return
      catch e
         path(oldpath);
         rethrow(e)
      end
   end

   % If the toolbox is active, issue a warning, but suppress warnings about
   % filename conflicts
   withwarnoff('MATLAB:dispatcher:nameConflict');
   [tbname, ~, ~] = validatetoolbox(tbname, mfilename, 'TBNAME', 1);

   % I started to add the onpath check after a situation where startup failed so
   % standard toolboxes were not actually activated but marked active in the
   % directory, then decided, what's the harm in just adding the toolboxes to
   % the path whether or not they are already active? So I commented out the
   % entire thing
   % if ~isempty(wid)
   %    warning(wid, msg)
   %
   %    % The toolbox could be marked active but not on the path if startup or
   %    % finish errored
   %    % onpath = isfile(tbpath);
   %    % % additional logic to add the toolbox before returning ...
   %
   %    return
   % end

   % Otherwise, proceed with activating the toolbox
   toolboxes = readtbdirectory(gettbdirectorypath);
   tbidx = findtbentry(toolboxes, tbname);

   % Alert the user the toolbox is being activated
   printmessage(tbname, silent, except, asproject)

   % Set the active state
   toolboxes.active(tbidx) = true;

   % Get the toolbox source path
   tbpath = toolboxes.source{tbidx};

   % Update May 2025 - repair tb parent path. Flat-registered toolboxes
   % (no library subfolder) come back from the CSV as a missing string,
   % which brace-indexing cannot convert; treat missing as flat.
   libname = toolboxes.library(tbidx);
   if ismissing(libname) || libname == ""
      [parent, folder] = fileparts(fileparts(tbpath));
   else
      % account for the library folder
      [parent, folder] = fileparts(fileparts(fileparts(tbpath)));
   end

   % Confirm the folder name matches the toolbox name? Not sure I've enforced
   % that, I think custom names are allowed if the full path is specified when
   % addtoolbox is initially called, so don't do this for now.
   if ~strcmp(folder, tbname)
      % pass
   end

   if ~strcmp(fullfile(parent, folder), mgetenv('MATLAB_TOOLBOX_PATH'))
      tbpath = strrep(tbpath, parent, mgetenv('MATLAB_TOOLBOX_PATH'));
      toolboxes.source{tbidx} = tbpath;
   end

   % If the toolbox folder doesn't exist, issue an error
   % Mar 2026 - replaced isfolder with istoolbox, which checks if folder exists
   % under MATLAB_TOOLBOX_PATH
   if ~istoolbox(tbname)
      eid = 'MATFUNCLIB:manager:toolboxNotFound';
      msg = 'toolbox not found';
      throw(MException(eid, msg));
   end

   % Add toolbox paths
   pathadd(tbpath, true, pathloc, except, 'addpath', true);

   % cd to the activated tb if requested
   if strcmp(postset, 'goto')
      cd(tbpath);
   end

   % Rewrite the directory
   writetbdirectory(toolboxes);

   % Return success
   success = true;
   if nargout == 1
      varargout{1} = success;
   else
      nargoutchk(0, 1)
   end
end

%%
function printmessage(tbname, silent, except, asproject)
   if not(silent)

      msg = ['activating ' tbname];

      if notempty(except)
         msg = strjoin({msg, 'except', except{:}}); %#ok<CCAT>
      end

      if asproject
         msg = [msg, ' ', 'asproject'];
      end

      disp(msg)
   end
end

%% Local Functions
function [tbname, except, pathloc, posthook, silent, asproject] = ...
      parseinputs(tbname, funcname, varargin)

   persistent parser
   if isempty(parser)
      parser = inputParser;
      parser.FunctionName = funcname;
      parser.addRequired('tbname', @isscalartext);
      parser.addOptional('posthook', 'none', @validPostHook);
      parser.addParameter('except', {}, @ischarlike); % can be nonscalar text
      parser.addParameter('pathloc', '-end', @isscalartext);
      parser.addParameter('silent', false, @islogicalscalar);
      parser.addParameter('asproject', false, @islogicalscalar);
      parser.addParameter('userhooks', '', @isfile); % not implemented
   end
   parser.parse(tbname, varargin{:});
   tbname = char(parser.Results.tbname);
   except = cellstr(parser.Results.except); % can be multiple tbx names
   pathloc = char(parser.Results.pathloc);
   posthook = char(parser.Results.posthook);
   silent = parser.Results.silent;
   asproject = parser.Results.asproject;
   % Explicit project activation selects checkout code unless told to append.
   if asproject && any(strcmp(parser.UsingDefaults, 'pathloc'))
      pathloc = '-begin';
   end
end

function tf = validPostHook(x)
   tf = isoneof(x, {'goto'});
end
