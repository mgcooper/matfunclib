function S = mergestructs(S, T)
   %MERGESTRUCTS Combine fields of input structures into a single structure
   %
   %   Output structure will contain all fields and their corresponding values
   %   of the two input structures. If a field is present in both input
   %   structures, the field in S is used, and a warning is produced. This
   %   warning can be turned off using warning('off', "mergestructs:commonfield")
   %
   %   Example:
   %   S.one = 1;
   %   T.two = 2;
   %   mergestructs(S,T)
   %
   %   ans =
   %   struct with fields:
   %     one: 1
   %     two: 2
   %
   %   Inputs:
   %   S       first structure to merge
   %   T       second structure to merge
   %
   %   Output:
   %   S       combination structure
   %
   % See also: 
   
   arguments
      S(:,1)
      T(:,1)
   end

   % for octave compatibility. Octave parses arguments blocks without
   % validating them, so the class check runs here.
   if ~isstruct(S) || ~isstruct(T)
      error('mergestructs:invalidType', 'all inputs must be of type struct');
   end

   % S keeps each common field. Drop them from T before either merge helper
   % runs, so each common field keeps its S value and warns once.
   f = fieldnames(T);
   T = rmfield(T, f(cellfun(@(name) checkfield(S, name), f)));

   % Merge a non-empty array S element by element. Octave gives its struct
   % assignment errors no identifier, so the dispatch tests the shape of S.
   if ~isscalar(S) && ~isempty(S)
      S = mergenonscalarstructs(S,T);
      return
   end

   % try scalar merge; an empty S or T has no values to assign, so a
   % failed assignment keeps S
   try
      S = mergescalarstructs(S,T);
   catch
   end
end

function S = mergescalarstructs(S,T)
   f = fieldnames(T);
   for n = 1:length(f)
      S.(f{n}) = T.(f{n});
   end
end

function S = mergenonscalarstructs(S,T)
   f = fieldnames(T);
   if numel(S) == numel(T) && ~isscalar(S)
      for n = 1:numel(f)
         try % num2cell converts arrays of any type to cell, so may not need try
            % not sure about num2cell vs {} vs mat2cell
            % C = num2cell([T.(f{n})]);
            C = {T.(f{n})};
            [S(:).(f{n})] = deal(C{:});
         catch
         end
      end
   end
end

function tf = checkfield(S,f)
   tf = isfield(S, f);
   if tf
      warning("mergestructs:commonfield",...
         "Field '%s' exists in both structures.", f);
   end
end
