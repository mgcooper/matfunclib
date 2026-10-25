function [changed, replacement] = replacePackagePrefix( ...
      pathname, oldPrefix, newPrefix, dryrun)
   %REPLACEPACKAGEPREFIX Rewrite namespace tokens with rollback on failure.
   %
   % changed = tbx.internal.replacePackagePrefix(folder, old, new, true)
   % reports changed M-files and JSON files without writing them.
   % Pass false to write. The default is a dry run.
   % Prefixes may have a leading + or trailing dot. Sandbox files stay intact.
   % The caller owns any package-folder move; this function changes file text.
   % The second output contains planned uint8 bytes, aligned with changed paths.
   % Source/provenance catalogues retain their original namespace references.
   %
   % See also: movefile

   arguments
      pathname (1,:) char {mustBeFolder}
      oldPrefix (1,:) char
      newPrefix (1,:) char
      dryrun (1,1) logical = true
   end

   % Validate both names before opening any destination for writing.
   oldPrefix = stripPrefix(oldPrefix);
   newPrefix = stripPrefix(newPrefix);
   [resolved, attributes] = fileattrib(pathname);
   if ~resolved
      error('replacePackagePrefix:unreadableFolder', ...
         'Cannot resolve the input folder: %s', pathname)
   end
   pathname = attributes.Name;
   listing = [dir(fullfile(pathname, '**', '*.m')); ...
      dir(fullfile(pathname, '**', '*.json'))];
   paths = fullfile({listing.folder}, {listing.name});
   excluded = cellfun(@(p) any(strcmp(strsplit( ...
      p(numel(pathname)+2:end), filesep), 'sandbox')), paths);
   excluded = excluded | ismember({listing.name}, ...
      {'tooling-sources.json', 'tooling-provenance.json'});
   listing = listing(~excluded & ~strncmp({listing.name}, '.', 1));
   paths = fullfile({listing.folder}, {listing.name});
   original = cell(size(paths));
   replacement = cell(size(paths));
   modified = false(size(paths));

   % Plan every change first so invalid input cannot leave a partial rewrite.
   for k = 1:numel(paths)
      original{k} = readBytes(paths{k});
      text = native2unicode(original{k}.', 'UTF-8');
      text = replaceToken(text, oldPrefix, newPrefix);
      if ~strcmp(oldPrefix, upper(oldPrefix))
         text = replaceToken(text, upper(oldPrefix), upper(newPrefix));
      end
      replacement{k} = unicode2native(text, 'UTF-8').';
      modified(k) = ~isequal(original{k}, replacement{k});
   end
   paths = paths(modified);
   original = original(modified);
   replacement = replacement(modified);
   changed = string(paths(:));
   if dryrun
      if nargout == 0
         disp(changed)
      end
      return
   end

   % Restore every attempted file if a write fails, including a partial write.
   attempted = 0;
   try
      for k = 1:numel(paths)
         attempted = k;
         writeBytes(paths{k}, replacement{k});
      end
   catch failure
      for k = attempted:-1:1
         try
            writeBytes(paths{k}, original{k});
         catch restoreFailure
            failure = addCause(failure, restoreFailure);
         end
      end
      rethrow(failure)
   end
end

function prefix = stripPrefix(prefix)
   % Namespace names must be valid identifiers rather than arbitrary patterns.
   if startsWith(prefix, '+')
      prefix = prefix(2:end);
   end
   if endsWith(prefix, '.')
      prefix = prefix(1:end-1);
   end
   if ~isvarname(prefix)
      error('replacePackagePrefix:invalidPrefix', ...
         'A package prefix must be one MATLAB identifier: %s', prefix)
   end
end

function text = replaceToken(text, oldPrefix, newPrefix)
   % Match qualified names and package path components, not identifier pieces.
   pattern = ['(?<![A-Za-z0-9_.])' oldPrefix '\.'];
   text = regexprep(text, pattern, [newPrefix '.']);
   pattern = ['(?<![A-Za-z0-9_])\+' oldPrefix '(?![A-Za-z0-9_])'];
   text = regexprep(text, pattern, ['+' newPrefix]);
end

function bytes = readBytes(filename)
   % Raw reads retain newline and encoding bytes for rollback.
   [fid, message] = fopen(filename, 'rb');
   if fid < 0
      error('replacePackagePrefix:readFailed', '%s: %s', filename, message)
   end
   cleanup = onCleanup(@() fclose(fid));
   bytes = fread(fid, Inf, '*uint8');
   clear cleanup
end

function writeBytes(filename, bytes)
   % Check short writes before reporting that a namespace change succeeded.
   [fid, message] = fopen(filename, 'wb');
   if fid < 0
      error('replacePackagePrefix:writeFailed', '%s: %s', filename, message)
   end
   cleanup = onCleanup(@() fclose(fid));
   count = fwrite(fid, bytes, 'uint8');
   if count ~= numel(bytes)
      error('replacePackagePrefix:writeFailed', ...
         'Incomplete write to %s.', filename)
   end
   clear cleanup
end
