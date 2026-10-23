function report = toolingsnapshot(action, projectRoot, options)
   %TOOLINGSNAPSHOT Record, check or refresh local toolbox tooling.
   %
   % report = toolingsnapshot(action, projectRoot, SourceRoot=source, ...
   %    Namespace=prefix)
   %
   % Actions are "stamp", "check" and "refresh". SourceRoot identifies the
   % matfunclib checkout whose toolbox/tooling-sources.json governs the copy.
   % Stamp validates a fresh copy and writes tooling-provenance.json.
   % Check without SourceRoot compares local files with recorded fingerprints.
   % Check with SourceRoot also compares the maintained sources and template.
   % Refresh requires SourceRoot and unchanged managed local files. It never
   % writes project-owned files. A changed source/copy pin needs reclassification.
   % No startup function calls this command. Stamped runtime code stays local.
   %
   % Namespace defaults to the recorded namespace, or "tbx" for a fresh copy.
   % The report identifies each source, destination, owner and refresh rule.
   % Every mismatch throws an error; success is true only after all checks pass.

   arguments
      action (1,1) string {mustBeMember(action,["stamp","check","refresh"])}
      projectRoot (1,1) string {mustBeFolder}
      options.SourceRoot (1,1) string = ""
      options.Namespace (1,1) string = ""
   end

   % Resolve the saved namespace before checking an existing local snapshot.
   projectRoot = string(java.io.File(char(projectRoot)).getCanonicalPath());
   manifestPath = fullfile(projectRoot, 'tooling-provenance.json');
   localCatalogue = fullfile(projectRoot, 'tooling-sources.json');
   saved = [];
   if isfile(manifestPath)
      saved = jsondecode(fileread(manifestPath));
      requireManifest(saved);
   end
   namespace = options.Namespace;
   if strlength(namespace) == 0
      if isempty(saved)
         namespace = "tbx";
      else
         namespace = string(saved.namespace);
      end
   end
   if ~isvarname(namespace) || (~isempty(saved) && ...
         namespace ~= string(saved.namespace))
      error('toolingsnapshot:namespace', ...
         'Namespace must be one identifier and match existing provenance.')
   end

   % Local validation runs before refresh can replace any managed byte.
   if action == "stamp" && ~isempty(saved)
      error('toolingsnapshot:alreadyStamped', ...
         'Provenance exists: %s. Use check or explicit refresh.', manifestPath)
   elseif ~isempty(saved)
      checkLocal(projectRoot, localCatalogue, saved);
   elseif action == "refresh" || ...
         (action == "check" && strlength(options.SourceRoot) == 0)
      error('toolingsnapshot:missingProvenance', ...
         'No local provenance exists: %s.', manifestPath)
   end
   if strlength(options.SourceRoot) == 0
      if action ~= "check"
         error('toolingsnapshot:sourceRequired', ...
            '%s requires an explicit SourceRoot.', action)
      end
      report = makeReport(action, manifestPath, saved, 'recorded-local');
      return
   end

   % The maintained catalogue defines expected bytes before any write occurs.
   sourceRoot = string(java.io.File(char(options.SourceRoot)).getCanonicalPath());
   [current, expected, catalogueBytes] = sourceSnapshot(sourceRoot, namespace);
   checkInventory(projectRoot, current);
   if action ~= "refresh"
      requireBytes(localCatalogue, catalogueBytes, ...
         'toolbox/tooling-sources.json', 'catalogue');
      checkExpected(projectRoot, current, expected, action == "stamp");
   else
      % Membership changes require deliberate migration, not automatic deletion.
      oldPaths = string({saved.files.destination});
      newPaths = string({current.files.destination});
      oldOwners = string({saved.files.owner});
      newOwners = string({current.files.owner});
      if ~isequal(oldPaths, newPaths) || ~isequal(oldOwners, newOwners)
         error('toolingsnapshot:membershipChanged', ...
            'Catalogue membership changed. Reconcile it before refresh.')
      end
   end

   % Project-owned files retain their actual local fingerprint for provenance.
   for k = 1:numel(current.files)
      entry = current.files(k);
      if strcmp(entry.owner, 'project')
         filename = fullfile(projectRoot, entry.destination);
         if isfile(filename)
            current.files(k).sha256 = hashBytes(readBytes(filename));
         else
            current.files(k).sha256 = '';
         end
      end
   end
   if action == "stamp"
      writeTransaction({manifestPath}, {jsonBytes(current)});
   elseif action == "refresh"
      % Recheck local fingerprints immediately before the transaction starts.
      checkLocal(projectRoot, localCatalogue, saved);
      managed = ~strcmp({current.files.owner}, 'project');
      paths = cellstr(fullfile(projectRoot, ...
         string({current.files(managed).destination})));
      bytes = expected(managed);
      paths = [paths(:); {char(localCatalogue)}; {char(manifestPath)}];
      bytes = [bytes(:); {catalogueBytes}; {jsonBytes(current)}];
      writeTransaction(paths, bytes);
   end
   report = makeReport(action, manifestPath, current, 'maintained-source');
end

function [snapshot, expected, catalogueBytes] = sourceSnapshot(root, namespace)
   % One catalogue supplies ownership and the source-to-template differences.
   template = fullfile(root, 'toolbox');
   catalogueFile = fullfile(template, 'tooling-sources.json');
   if ~isfile(catalogueFile)
      error('toolingsnapshot:missingCatalogue', ...
         'Missing maintained catalogue: %s.', catalogueFile)
   end
   catalogueBytes = readBytes(catalogueFile);
   catalogue = jsondecode(native2unicode(catalogueBytes.', 'UTF-8'));
   catalogue = requireCatalogue(catalogue);
   shared = catalogue.shared;
   templateOwned = string(catalogue.templateOwned(:));
   projectOwned = string(catalogue.projectOwned(:));
   destinations = [string({shared.destination}).'; templateOwned; projectOwned];
   if numel(unique(destinations)) ~= numel(destinations)
      error('toolingsnapshot:catalogue', 'Catalogue destinations must be unique.')
   end
   expected = cell(numel(destinations), 1);
   empty = struct('destination', '', 'source', '', 'owner', '', ...
      'rule', '', 'reason', '', 'sha256', '', 'sourceSha256', '', ...
      'templateSha256', '');
   entries = repmat(empty, numel(destinations), 1);

   % Validate shared variants against source bytes before namespace rewriting.
   for k = 1:numel(shared)
      spec = shared(k);
      requireRelative(spec.source);
      source = readBytes(fullfile(root, spec.source));
      copy = readBytes(fullfile(template, spec.destination));
      sourceHash = hashBytes(source);
      if ~strcmp(sourceHash, spec.sourceSha256)
         mismatch(spec.destination, spec.source, spec.rule, ...
            'maintained source fingerprint changed; reclassify the catalogue');
      end
      switch spec.rule
         case 'identity'
            wanted = source;
         case 'pinned'
            if ~strcmp(hashBytes(copy), spec.copySha256)
               mismatch(spec.destination, spec.source, spec.rule, ...
                  'pinned copy changed; reclassify both files before refresh');
            end
            wanted = copy;
         case 'transform'
            text = native2unicode(source.', 'UTF-8');
            for n = 1:numel(spec.transforms)
               pair = spec.transforms(n);
               hits = strfind(text, pair.before);
               if isempty(pair.before) || numel(hits) ~= pair.count
                  error('toolingsnapshot:staleTransform', ...
                     '%s <- %s: transform %d requires %d matches, found %d.', ...
                     spec.destination, spec.source, n, pair.count, numel(hits))
               end
               text = strrep(text, pair.before, pair.after);
            end
            wanted = unicode2native(text, 'UTF-8').';
         otherwise
            error('toolingsnapshot:catalogue', ...
               'Unknown rule for %s: %s.', spec.destination, spec.rule)
      end
      if ~isequal(copy, wanted)
         mismatch(spec.destination, spec.source, spec.rule, ...
            'template differs from the classified source bytes');
      end
      entries(k) = makeEntry(spec.destination, spec.source, 'shared', ...
         spec.rule, spec.reason, sourceHash, hashBytes(copy));
      expected{k} = copy;
   end

   % Template ownership records a maintained source, not independent equality.
   for k = numel(shared)+1:numel(destinations)
      destination = char(destinations(k));
      bytes = readBytes(fullfile(template, destination));
      owner = 'template';
      rule = 'copy-template';
      reason = 'Maintained in the toolbox template; compare copied provenance.';
      if k > numel(shared)+numel(templateOwned)
         owner = 'project';
         rule = 'manual-reconciliation';
         reason = 'Project-owned after stamping; preserve and merge manually.';
      end
      entries(k) = makeEntry(destination, ['toolbox/' destination], ...
         owner, rule, reason, hashBytes(bytes), hashBytes(bytes));
      expected{k} = bytes;
   end

   % Reuse the seeder's token rules rather than maintaining a second rewriter.
   if namespace ~= string(catalogue.templateNamespace)
      oldPath = path;
      cleanup = onCleanup(@() path(oldPath));
      addpath(fullfile(template, 'toolbox'), '-begin');
      rewriter = 'tbx.internal.replacePackagePrefix';
      actual = string(which(rewriter));
      wanted = fullfile(template, 'toolbox', '+tbx', '+internal', ...
         'replacePackagePrefix.m');
      if actual ~= wanted
         error('toolingsnapshot:rewriter', ...
            'Expected maintained rewriter %s; resolved %s.', wanted, actual)
      end
      [changed, replacements] = tbx.internal.replacePackagePrefix(char(template), ...
         catalogue.templateNamespace, char(namespace), true);
      for k = 1:numel(destinations)
         match = find(changed == fullfile(template, destinations(k)));
         if ~isempty(match)
            expected{k} = replacements{match};
         end
      end
      clear cleanup
   end

   % The manifest carries relative destinations and hashes, never runtime paths.
   for k = 1:numel(entries)
      entries(k).destination = char(replace(string(entries(k).destination), ...
         "+"+string(catalogue.templateNamespace)+"/", "+"+namespace+"/"));
      entries(k).sha256 = hashBytes(expected{k});
   end
   privateDirectory = replace(string(catalogue.privateDirectory), ...
      "+"+string(catalogue.templateNamespace)+"/", "+"+namespace+"/");
   snapshot = struct('schemaVersion', 1, 'namespace', char(namespace), ...
      'catalogueSha256', hashBytes(catalogueBytes), ...
      'privateDirectory', char(privateDirectory), 'files', entries);
   checkInventory(template, struct('privateDirectory', ...
      catalogue.privateDirectory, 'files', ...
      arrayfun(@(k) makeEntry(char(destinations(k)), '', '', '', '', '', ''), ...
      (1:numel(destinations)).')));
end

function entry = makeEntry(destination, source, owner, rule, reason, sourceHash, copyHash)
   % Use the same fields for source checks and persisted local provenance.
   requireRelative(destination);
   entry = struct('destination', destination, 'source', source, ...
      'owner', owner, 'rule', rule, 'reason', reason, 'sha256', copyHash, ...
      'sourceSha256', sourceHash, 'templateSha256', copyHash);
end

function checkLocal(root, catalogueFile, saved)
   % A local edit cannot become an accepted baseline through explicit refresh.
   if ~isfile(catalogueFile) || ...
         ~strcmp(hashBytes(readBytes(catalogueFile)), saved.catalogueSha256)
      error('toolingsnapshot:catalogueDrift', ...
         'Local catalogue differs from recorded provenance: %s.', catalogueFile)
   end
   checkInventory(root, saved);
   for k = 1:numel(saved.files)
      entry = saved.files(k);
      requireRelative(entry.destination);
      if strcmp(entry.owner, 'project')
         continue
      end
      filename = fullfile(root, entry.destination);
      if ~isfile(filename) || ...
            ~strcmp(hashBytes(readBytes(filename)), entry.sha256)
         mismatch(entry.destination, entry.source, entry.rule, ...
            'local file differs from recorded provenance; refresh refused');
      end
   end
end

function checkExpected(root, current, expected, stamping)
   % Existing project-owned files stay editable after their initial copy.
   for k = 1:numel(current.files)
      entry = current.files(k);
      if strcmp(entry.owner, 'project')
         continue
      end
      requireBytes(fullfile(root, entry.destination), expected{k}, ...
         entry.source, entry.rule);
   end
   if ~stamping && isfile(fullfile(root, 'tooling-provenance.json'))
      % Source hashes also detect changed sources whose output bytes agree.
      saved = jsondecode(fileread(fullfile(root, 'tooling-provenance.json')));
      changed = find(string({saved.files.sourceSha256}) ~= ...
         string({current.files.sourceSha256}), 1);
      if ~isempty(changed)
         entry = current.files(changed);
         error('toolingsnapshot:sourceDrift', ...
            '%s <- %s [%s]: source fingerprint changed. Use explicit refresh.', ...
            entry.destination, entry.source, entry.rule)
      end
   end
end

function checkInventory(root, snapshot)
   % Private-function lookup must never pick an unclassified helper.
   requireRelative(snapshot.privateDirectory);
   folder = fullfile(root, snapshot.privateDirectory);
   listing = dir(folder);
   actual = string({listing.name});
   actual = sort(actual(actual ~= "." & actual ~= ".."));
   prefix = string(snapshot.privateDirectory)+"/";
   paths = string({snapshot.files.destination});
   expected = sort(extractAfter(paths(startsWith(paths, prefix)), prefix));
   if ~isequal(actual(:), expected(:))
      error('toolingsnapshot:inventory', ...
         ['%s: unknown [%s]; missing [%s]. ' ...
         'Every private helper needs a catalogue entry.'], ...
         folder, strjoin(setdiff(actual, expected), ', '), ...
         strjoin(setdiff(expected, actual), ', '))
   end
end

function catalogue = requireCatalogue(catalogue)
   % Reject malformed metadata before it can select source or destination paths.
   required = {'schemaVersion','templateNamespace','privateDirectory', ...
      'shared','templateOwned','projectOwned'};
   if ~all(isfield(catalogue, required)) || catalogue.schemaVersion ~= 1 || ...
         ~strcmp(catalogue.templateNamespace, 'tbx')
      error('toolingsnapshot:catalogue', 'Unsupported tooling catalogue.')
   end
   % JSON object field order must not change the decoded entry collection.
   if iscell(catalogue.shared)
      entries = cellfun(@orderfields, catalogue.shared, 'UniformOutput', false);
      catalogue.shared = vertcat(entries{:});
   end
   requireRelative(catalogue.privateDirectory);
   paths = [string({catalogue.shared.destination}).'; ...
      string(catalogue.templateOwned(:)); string(catalogue.projectOwned(:))];
   for k = 1:numel(paths)
      requireRelative(paths(k));
   end
end

function requireManifest(saved)
   % An unsupported manifest must not grant refresh permission.
   if ~all(isfield(saved, {'schemaVersion','namespace','catalogueSha256', ...
         'privateDirectory','files'})) || saved.schemaVersion ~= 1
      error('toolingsnapshot:provenance', 'Unsupported tooling provenance.')
   end
end

function requireRelative(filename)
   % Catalogue paths stay inside their selected source or destination root.
   filename = string(filename);
   parts = split(filename, '/');
   if strlength(filename) == 0 || any(parts == "" | parts == "." | ...
         parts == "..") || contains(filename, '\') || contains(filename, ':')
      error('toolingsnapshot:path', 'Invalid relative tooling path: %s.', filename)
   end
end

function requireBytes(filename, expected, source, rule)
   % Byte comparisons retain trailing newlines and the accepted D03 guarantee.
   if ~isfile(filename) || ~isequal(readBytes(filename), expected)
      mismatch(filename, source, rule, 'copied bytes differ or file is missing');
   end
end

function mismatch(destination, source, rule, reason)
   % Include the owning source and permitted refresh rule in every drift error.
   error('toolingsnapshot:drift', '%s <- %s [%s]: %s.', ...
      destination, source, rule, reason)
end

function report = makeReport(action, filename, snapshot, comparison)
   % Keep local fingerprint checks distinct from maintained-source comparisons.
   report = struct('success', true, 'action', action, ...
      'snapshot', filename, 'comparison', comparison, ...
      'namespace', snapshot.namespace, 'files', snapshot.files);
end

function bytes = jsonBytes(value)
   % A final newline makes saved metadata readable without changing file hashes.
   bytes = unicode2native([jsonencode(value, 'PrettyPrint', true) newline], ...
      'UTF-8').';
end

function hash = hashBytes(bytes)
   % SHA-256 binds the raw bytes instead of normalized text.
   digest = java.security.MessageDigest.getInstance('SHA-256');
   digest.update(bytes);
   hash = lower(reshape(dec2hex(typecast(digest.digest(), 'uint8'), 2).', 1, []));
end

function bytes = readBytes(filename)
   % Binary reads preserve encoding and newline bytes for comparisons.
   [fid, message] = fopen(filename, 'rb');
   if fid < 0
      error('toolingsnapshot:read', '%s: %s.', filename, message)
   end
   cleanup = onCleanup(@() fclose(fid));
   bytes = fread(fid, Inf, '*uint8');
   clear cleanup
end

function writeTransaction(paths, bytes)
   % Save original bytes so a failed refresh cannot leave a partial update.
   original = cell(size(paths));
   existed = false(size(paths));
   for k = 1:numel(paths)
      % A local symbolic link must not redirect a managed write outside its path.
      file = java.io.File(char(paths{k}));
      if ~file.getCanonicalFile().equals(file.getAbsoluteFile())
         error('toolingsnapshot:redirectedPath', ...
            'Refusing to write through a redirected path: %s.', paths{k})
      end
      existed(k) = isfile(paths{k});
      if existed(k)
         original{k} = readBytes(paths{k});
      end
   end
   attempted = 0;
   try
      for k = 1:numel(paths)
         attempted = k;
         writeBytes(paths{k}, bytes{k});
      end
   catch failure
      for k = attempted:-1:1
         try
            if existed(k)
               writeBytes(paths{k}, original{k});
            elseif isfile(paths{k})
               delete(paths{k});
            end
         catch restoreFailure
            failure = addCause(failure, restoreFailure);
         end
      end
      rethrow(failure)
   end
end

function writeBytes(filename, bytes)
   % Short writes must fail before a refresh reports success.
   [fid, message] = fopen(filename, 'wb');
   if fid < 0
      error('toolingsnapshot:write', '%s: %s.', filename, message)
   end
   cleanup = onCleanup(@() fclose(fid));
   count = fwrite(fid, bytes, 'uint8');
   if count ~= numel(bytes)
      error('toolingsnapshot:write', 'Incomplete write: %s.', filename)
   end
   clear cleanup
end
