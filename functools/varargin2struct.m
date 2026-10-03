function S = varargin2struct(pairs, opts)
   %VARARGIN2STRUCT Convert name-value pairs to a scalar structure.
   %
   % S = VARARGIN2STRUCT(PAIRS) accepts a row cell array of alternating names
   % and values. Names must be char rows or string scalars. Values retain
   % their types, including cell values. An unmatched trailing name is ignored.
   %
   % S = VARARGIN2STRUCT(PAIRS, Defaults = DEFAULTS) fills unspecified fields
   % from scalar struct DEFAULTS. Supplied pairs override matching defaults.
   % Empty PAIRS returns DEFAULTS unchanged; DEFAULTS defaults to struct().
   %
   % S = VARARGIN2STRUCT(PAIRS, OnDuplicate = "last") keeps the last value
   % for each repeated name. The default "error" raises MATLAB:DuplicateFieldName.
   % Invalid name types raise matfunclib:varargin2struct:invalidName.
   %
   % See also: struct2varargin, parseparampairs, cell2struct, mergestructs

   arguments
      pairs (1,:) cell
      opts.Defaults (1,1) struct = struct()
      opts.OnDuplicate (1,1) string ...
         {mustBeMember(opts.OnDuplicate, ["error", "last"])} = "error"
   end

   % A trailing name has no value and must not create a field.
   pairs = pairs(1:2*floor(numel(pairs)/2));
   if isempty(pairs)
      S = opts.Defaults;
      return
   end

   % Normalize names without converting string or cell values.
   nameidx = 1:2:numel(pairs)-1;
   if ~all(cellfun(@(name) isscalartext(name) && isrow(name), pairs(nameidx)))
      error('matfunclib:varargin2struct:invalidName', ...
         'Names must be char rows or string scalars.');
   end
   [pairs{nameidx}] = convertStringsToChars(pairs{nameidx});

   % Keep whole pairs so duplicate selection preserves each value's type.
   if opts.OnDuplicate == "last"
      [~, keep] = unique(pairs(1:2:end-1), 'last');
      keep = sort(keep(:).');
      pairs = reshape([pairs(2*keep-1); pairs(2*keep)], 1, []);
   end
   S = cell2struct(pairs(2:2:end), pairs(1:2:end-1), 2);

   % Ordinary overrides must not trigger mergestructs' common-field warning.
   defaults = rmfield(opts.Defaults, ...
      intersect(fieldnames(opts.Defaults), fieldnames(S)));
   S = mergestructs(S, defaults);
end
