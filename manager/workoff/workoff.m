function workoff(varargin)
   %WORKOFF Release working state and optionally update activefiles.
   %
   %    workoff(projectname)
   %    workoff('myproject', 'updatefiles', false)
   %
   %  Description
   %
   %    WORKOFF(PROJECTNAME) releases its working reason and selects 'default'.
   %    Direct and other dependency owners retain their paths and declarations.
   %    With UPDATEFILES=TRUE it saves and closes editor files.
   %
   %    WORKOFF() Without any arguments deactivates the current active project
   %    and activates project "default".
   %
   %    WORKOFF(_,'UPDATEFILES', FALSE) Does not update the activefiles list
   %    associated with MYPROJECT to the current open files. Default is true,
   %    the current open files are saved to the activefiles property for
   %    MYPROJECT. If the editor holds none of the stored files,
   %    setprojectfiles keeps the stored list and warns, because that
   %    session never reopened them. This syntax also works if PROJECTNAME
   %    is not provided as described above.
   %
   % See also: workon, manager, addproject

   % TODO: save open variables in struct then save as .mat file, save open
   % figures, and save help docs? couldn't find a built in or fex method but see
   % gethelpdoclink, it gets the active one.

   % problematic behavior: workoff updates activefiles but not activeproject
   % - call workoff during session
   % - activefiles are updated and closed, but activeproject is not
   % - close matlab
   % - finish.m calls workoff
   % - workoff sets the activeproject activefiles to the files open in the
   % editor, which are not the files for the activeproject
   %
   % To fix this, workoff sets the activeproject to 'default', which is the
   % right method, but it is still problematic to call workoff from finish.m,
   % here's why:
   % - close matlab
   % - finish.m calls workoff
   % - workoff updates the activefiles and sets the activeproject to 'default'
   % - reopen matlab
   % - startup.m calls workon
   % - workon

   % parse inputs
   % Repair the existing sibling-library bootstrap without reconfiguring work.
   bootstrapfunctionpath();

   [projname, updatefiles] = parseinputs(mfilename, varargin{:});

   % deactivate the project
   disp(['deactivating ' projname]);

   % If successful, close the current project. NOTE: This removes paths so
   % subsequent manager functions won't run, so maybe Manager needs to be the
   % default project (not matfunclib, needs to be lightweight to quickly add
   % paths/run startup etc, besides Manager needs to be agnostic to matfunclib)
   %
   % Deactivated this for now, later add method to workon that ensures Manager
   % is on path.
   % job = onCleanup(@() close(currentProject));

   % update the active file list
   if updatefiles
      setprojectfiles(projname);
   end

   % Editor changes are opt-in; releasing work never releases direct owners.
   if updatefiles
      closeopenfiles();
   end

   % Deactivate exactly the dependencies this project's workon resolution
   % activated (ledger-tracked; manual activations are untouched). On a
   % code defect in the teardown (a missing deactivate), the catch unsets
   % the active project and then rethrows. The files are closed and the
   % paths removed by this point, so the registry and environment must
   % not keep naming the project as active.
   try
      depledger('release', ['working:project:' lower(projname)]);
      teardownprojectdeps(projname);
   catch teardownErr
      setprojectactive('default');
      rethrow(teardownErr)
   end

   % unset the active project
   setprojectactive('default');
end

%% subfunctions

function [projname, updatefiles] = parseinputs(funcname, varargin)
   parser = inputParser;
   parser.FunctionName = funcname;

   parser.addOptional('projectname', getactiveproject(), @validateProjectName);
   parser.addParameter('updatefiles', true, @islogicalscalar);
   parser.parse(varargin{:});

   projname = char(parser.Results.projectname);
   updatefiles = parser.Results.updatefiles;
end
