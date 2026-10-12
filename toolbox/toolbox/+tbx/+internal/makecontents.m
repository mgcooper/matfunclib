function makecontents(varargin)
   %MAKECONTENTS Make contents.m for each folder including package folders.
   %
   %  makecontents() Makes a Contents.m file for each folder in the
   %  projectpath/toolbox directory. This usage assumes this file is saved in:
   %  projectpath/toolbox/+tbx/+internal.
   %
   %  makecontents('-backup') Makes a backup of the current Contents.m file, if
   %  one exists, before updating it. The backup file is saved in the same
   %  directory with the date appended to the filename.
   %
   %  makecontents('-nobackup') updates without retaining a backup. Both modes
   %  create missing indexes and restore an existing index if generation fails.
   %  A generation failure raises after restoration, so build tasks cannot
   %  report success for an incomplete index.
   %
   % See also: updatecontents

   narginchk(0, 1)

   % Get the toolbox path and set the backup option
   tbxpath = toolboxpath(); % call private/toolboxpath function
   if nargin == 1
      option = validatestring(varargin{1}, {'-backup', '-nobackup'});
   else
      option = '-backup';
   end
   dobackup = strcmp(option, '-backup');

   if ~isfolder(tbxpath)
      error('toolbox folder not found')
   end

   % toolbox contents
   % tbxlist = what(tbxpath);

   % package and subpackage folders
   pkglist = mpackagefolders(tbxpath, "aspathlist", true, "asstring", true);

   % traverse package folders and generate a contents report in each one
   for thispkg = pkglist(:).'
      processOnePackage(thispkg, dobackup);
   end
end

%% subfunction to handle each package folder individually
function processOnePackage(thispkg, dobackup)
   %PROCESSONEPACKAGE Generate one index while preserving it after a failure.

   % With "mfiles", true, this will return an empty list for docs/html folders.
   filelist = listfiles(thispkg, "aslist", true, ...
      "fullpath", true, "asstring", true, "mfiles", true);

   if isempty(filelist)
      return
   end

   % Keep the original outside the package so the new index cannot list it.
   % Register cleanup before copying so every error path owns its scratch file.
   originalfile = fullfile(thispkg, 'Contents.m');
   hadContents = isfile(originalfile);
   tmpfile = tempname;
   backupGuard = onCleanup(@() removeTemporaryFile(tmpfile));
   if hadContents
      copyfile(originalfile, tmpfile);
   end

   % The same writer creates missing indexes and updates existing ones. Restore
   % an old index, or remove a partial new one, before propagating a failure.
   originalFolder = pwd;
   folderGuard = onCleanup(@() cd(originalFolder));
   cd(thispkg);
   try
      updatecontents();
   catch exception
      if hadContents
         copyfile(tmpfile, originalfile);
      elseif isfile(originalfile)
         delete(originalfile);
      end
      rethrow(exception)
   end
   clear folderGuard

   % Retain the prior contents only when requested; the cleanup guard removes
   % the disposable copy in -nobackup mode and after failed generation.
   if hadContents && dobackup
      backupname = fullfile(thispkg, backupfile('Contents.m'));
      movefile(tmpfile, backupname);
   end
   clear backupGuard
end
%% local functions
function removeTemporaryFile(tmpfile)
   %REMOVETEMPORARYFILE Remove only this generation's remaining scratch copy.

   arguments
      tmpfile (1,:) char
   end

   % Successful backup mode moves the file; other paths leave it for cleanup.
   if isfile(tmpfile)
      delete(tmpfile);
   end
end
%% oncleanup object

% To use this, it might work to put the object creation after the try-catch and
% pass it the success flag, but i think it would require storing all objects so
% they all execute at the end, which should work in this case since each object
% would know the full path to the files and the success state.

% Create a cleanup object to restore the original file in case of error
% onCleanupObj = onCleanup(@() cleanupfun(success, tmpfile, originalfile, backupfile));

% % finish the backup
% function cleanupfun(success, tmpfile, ogfile, bkfile)
% if success
%     % successful - move the temporary backup to the backup file
%     movefile(tmpfile, bkfile);
% else
%     % unsuccessful - restore the original file
%     movefile(tmpfile, ogfile);
% end

%% Notes

% runreport('contentsrpt')
% contentsrpt(thispkg)
% this is in the FSDA toolbox
% makecontentsfileFS('dirpath',thispkg,'NameOutputFile','Contents.m');

% % this would back up to the top-level internal/ dir, but then we need to track
% % whcih package or folder the Contents.m came from, so decided to not use it
% dstfolder = tbx.internal.projectpath('toolbox/internal');
%
% if ~isfolder(dstfolder)
%    fprintf( ...
%       ['%s expected %s to exist,\n' ...
%       'backing up %s to top level project folder\n'], ...
%       upper(funcname), dstfolder, filelist(ifile))
%    newfile = fullfile(tbx.internal.projectpath('toolbox'), newfile);
% else
%    newfile = fullfile(dstfolder, newfile);
% end
