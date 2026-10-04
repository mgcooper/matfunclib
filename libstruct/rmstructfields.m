function S = rmstructfields(S, fields, option)
   %RMSTRUCTFIELDS remove or keep fields from scalar or non-scalar structure
   %
   %  S = rmstructfields(S, fields)
   %  S = rmstructfields(S, fields, 'drop')
   %  S = rmstructfields(S, fields, 'keep')
   %
   % Description
   %  S = rmstructfields(S, fields, option) removes or keeps fields from S, a
   %  scalar or non-scalar struct. FIELDS is a cellstr array of field names,
   %  char, or string. OPTION specifies whether to 'drop' or 'keep' the fields.
   %  The default OPTION is 'drop', which replicates standard rmfield behavior.
   %  The output keeps the input shape, including empty arrays.
   %  Retained fields keep their values.
   %
   % % Example with scalar struct
   %  s.a = 1; s.b = 2; s.c = 3;
   %  s = rmstructfields(s, {'a', 'b'}, 'drop')
   %
   %  s.a = 1; s.b = 2; s.c = 3;
   %  s = rmstructfields(s, {'a', 'b'}, 'keep')
   %
   % % Example with nonscalar struct
   %  s = arrayfun(@(x) struct('a', x), 1:10);
   %  s = arrayfun(@(s, x) setfield(s, 'b', x), s, 2:11);
   %  s = arrayfun(@(s, x) setfield(s, 'c', x), s, 3:12);
   %  s = arrayfun(@(s) setfield(s, 'd', magic(3)), s); % non-scalar field
   %
   %  s = rmstructfields(s, {'a', 'b'}, 'drop')
   %
   % % Example of "keep" with nonscalar struct
   %  s = arrayfun(@(x) struct('a', x), 1:10);
   %  s = arrayfun(@(s, y) setfield(s, 'b', y), s, 2:11);
   %  s = arrayfun(@(s, y) setfield(s, 'c', y), s, 3:12);
   %
   %  s = rmstructfields(s, {'a', 'b'}, 'keep')
   %
   % See also: rmfield, commonfields, addstructfields, catstructfields

   % Check inputs
   if nargin < 3
      option = 'drop';
   end
   validateattributes(S, {'struct'}, {}, mfilename, 'S', 1)
   option = validatestring(option, {'drop', 'keep'}, mfilename, 'option', 3);

   if ischar(fields) || isstring(fields)
      fields = cellstr(fields);
   end

   % Determine fields to remove based on the option
   switch option
      case 'drop'
         fields = intersect(fieldnames(S), fields);
      case 'keep'
         fields = setdiff(fieldnames(S), fields);
   end

   if isempty(fields)
      return
   end

   % Native removal preserves array shape, empty arrays and field values.
   S = rmfield(S, fields);
end
