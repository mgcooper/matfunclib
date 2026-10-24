function workon(varargin)
   %WORKON Add project to path and make it the working directory.
   %
   %    workon(projectname)
   %    workon(projectname, 'updatefiles', false)
   %
   %  Description
   %
   %    WORKON(PROJECTNAME) validates dependencies and declared environment
   %    values before releasing the previous working reason. It acquires paths,
   %    changes to the project root, selects the working project, and runs its
   %    Config and userhooks. Safe Setup path selection runs through depledger.
   %    A failed entry restores manager-owned state, not arbitrary hook writes.
   %    Direct activations survive working-project switches.
   %    If the project folder does not exist, WORKON warns and returns before it
   %    changes the active project.
   %
   %    WORKON(PROJECTNAME, 'UPDATEFILES', FALSE) does not update the active
   %    files list when calling WORKOFF to deactivate the current active project
   %    prior to activating PROJECTNAME. Use UPDATEFILES=FALSE to retain the
   %    active files list when switching projects, ignoring any new files opened
   %    during the current session. If UPDATEFILES=TRUE (the default behavior),
   %    a list of all files currently open in the the matlab editor is saved to
   %    the 'activefiles' field in the project directory prior to deactivating
   %    the current active project. If PROJECTNAME is the current active project
   %    and UPDATEFILES=TRUE, the active files for PROJECTNAME are updated. The
   %    default option is TRUE.
   %    Repeating WORKON for the current project repairs missing owned paths.
   %    With UPDATEFILES=FALSE it runs no hooks or editor-file operations.
   %
   %    Note: The default behavior UPDATEFILES=TRUE enables efficient switching
   %    between projects during an active matlab session. If startup.m calls
   %    workon, no files are open. setprojectfiles then keeps the stored
   %    activefiles list and warns, because an editor that holds none of
   %    the stored files means the session never reopened them. Use
   %    UPDATEFILES=FALSE when startup.m calls workon, or whenever no files
   %    are open, so workon skips the write.
   %
   %  See also: workoff, manager, addproject
   %
   %  Updates
   %
   %  - 11 Aug 2024, use updatefiles when activating the current active project
   %    to avoid overwriting the activefiles list on startup.
   %  - 25 Jul 2024, replaced USER_PROJECT_PATH with MATLAB_PROJECT_PATH. Note
   %    this is not used in this function.
   %  - 30 Jan 2023, only call workoff when switching to a new project.
   %  - 16 Jan 2023, save current project activefiles and close before opening
   %    new one.
   %  - 11 Jan 2023, support for activefiles; added Setup, Install, and Startup
   %    to Config source on startup behavior.
   %  - 30 Dec 2022, if Config.m exists in project directory, source it on goto.
   %  - 23 Nov 2022, added support for projects in USER_PROJECT_PATH in addition
   %    to MATLAB_PROJECT_PATH by adding it to buildprojectdirectory and adding
   %    method from activate.m that reads the folder from projectdirectory to
   %    build the projectpath instead of appending projectname to the
   %    MATLAB_PROJECT_PATH environment variable.
   %
   % TODO
   % - add if usejava('desktop') methods to not open or save editor files
   % - add a "writedirectory" flag to all functions, pass the updated
   %   projectlist back and forth, only writing it when necessary. Currently,
   %   all setproject** fucntions write the directory, so each time one of those
   %   is called, writeprjdirectory creates a backup.

   % Parse inputs.
   % Repair the existing sibling-library bootstrap without reconfiguring work.
   repaired = bootstrapfunctionpath();

   [projname, updatefiles] = parseinputs(mfilename, varargin{:});

   % Check if the project and its folder exist, or add a new project to the
   % directory. This comes before workoff so a failed check changes no state.
   if ~verifyproject(projname)
      return
   end

   % Validate B before releasing A, including cross-owner configuration conflicts.
   options = activationoptions(projname, 'asproject', true, 'silent', true);
   nodes = activationgraph(projname, options);
   owner = ['working:project:' lower(projname)];
   previous = getactiveproject('name');
   previousowner = ['working:project:' lower(previous)];
   depledger('validateTransition', owner, nodes, previousowner);
   same = strcmpi(projname, previous);
   if same && depledger('owns', owner)
      % Native-close recovery repairs paths without hooks, editor work or new owners.
      depledger('acquire', owner, nodes, repaired);
      if updatefiles
         setprojectfiles(projname);
      end
      return
   end
   snapshot = depledger('snapshot', owner);
   previousfolder = pwd;
   try
      % Validation is complete. Stage the working-reason replacement under a
      % manager snapshot; arbitrary script writes remain outside this rollback.
      if ~same
         depledger('release', previousowner);
      end
      depledger('acquire', owner, nodes, repaired);
      setprojectactive(projname);
      cd(nodes(end).root);
      [ok, ran] = configureproject(nodes(end).root, ...
         {'Config','Install','Startup','configfile','setupfile'});
      if ran && ~ok
         error('matfunclib:workon:configurationFailed', ...
            'Working configuration failed for %s.', projname);
      end
   catch failure
      depledger('restore', owner, snapshot);
      setprojectactive(previous);
      if isfolder(previousfolder)
         cd(previousfolder);
      end
      rethrow(failure)
   end
   % Editor changes occur only after working hooks succeeded.
   if ~same
      if updatefiles
         setprojectfiles(previous);
         closeopenfiles();
      end
      teardownprojectdeps(previous);
      openprojectfiles(projname);
   elseif updatefiles
      setprojectfiles(projname);
   end
end

%% INPUT PARSER
function [projname, updatefiles, force] = parseinputs(funcname, varargin)

   parser = inputParser;
   parser.FunctionName = funcname;
   % validateProjectName raises unless the name is a folder in
   % MATLAB_PROJECT_PATH. A registered name passes first, so a stale entry
   % whose folder was deleted reaches verifyproject, which reports it.
   parser.addOptional('projectname', getactiveproject(), @(name) ...
      isscalartext(name) && (isproject(name) || validateProjectName(name)));
   parser.addParameter('updatefiles', true, @islogicalscalar);
   parser.addParameter('force', false, @islogicalscalar);
   parser.parse(varargin{:});

   projname = char(parser.Results.projectname);
   updatefiles = parser.Results.updatefiles;
   force = parser.Results.force;
end

function onCleanupFun(projectlist) %#ok<*DEFNU>
   % this is how I would do it if i always passed projectlist around between
   % functions and never allowed it to be written during a function call, only
   % written here on cleanup:
   writeprjdirectory(projectlist)
end
