function S = renamestructfields(S, fields, newfields)
   %RENAMESTRUCTFIELDS Renames oldfields to newfields in struct S
   %
   %   S = RENAMESTRUCTFIELDS(S, FIELDS, NEWFIELDS)
   %   S is the struct in which to rename the fields
   %   FIELDS are the names of the fields to rename
   %   NEWFIELDS are the names to rename FIELDS to
   %   Renaming preserves array shape and field values.
   %   An existing destination receives the source value.
   %   Missing sources stay unchanged.
   %
   %   Copyright 2013-2014 The MathWorks, Inc.
   %
   %   mgc added the loop around multiple fields, reformatted for consistency
   %   with libstruct: renamed from renameStructField to renamestructfields,
   %   changed arguments 'struct', 'oldFieldNames', and 'newFieldNames' to 'S',
   %   'fields', and 'newfields'. added support for input char, string/array,

   if ischar(fields) || isstring(fields)
      fields = cellstr(fields);
   end

   if ischar(newfields) || isstring(newfields)
      newfields = cellstr(newfields);
   end


   for n = 1:numel(fields)
      oldFieldName = fields{n};
      newFieldName = newfields{n};

      if ~strcmp(oldFieldName, newFieldName)
         allNames = fieldnames(S);
         % Is the user renaming one field to be the name of another field?
         % Remember this.
         isOverwriting = ~isempty(find(strcmp(allNames, newFieldName), 1));
         matchingIndex = find(strcmp(allNames, oldFieldName));
         if ~isempty(matchingIndex)
            % Rebuild the container so arrays and cell-valued fields survive.
            values = struct2cell(S);
            if isOverwriting
               % Keep the existing destination's position when overwriting it.
               destination = strcmp(allNames, newFieldName);
               values(destination, :, :) = values(matchingIndex, :, :);
               values(matchingIndex, :, :) = [];
               allNames(matchingIndex) = [];
            else
               allNames{matchingIndex} = newFieldName;
            end
            S = reshape(cell2struct(values, allNames, 1), size(S));
         end
      end
   end
end
