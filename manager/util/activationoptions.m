function options = activationoptions(name, varargin)
   %ACTIVATIONOPTIONS Parse legacy and name-value navigation forms safely.
   % Consume ordinary pairs together so an exclusion named goto stays literal.
   args = cell(1, numel(varargin));
   count = 0;
   navigation = [];
   index = 1;
   while index <= numel(varargin)
      token = varargin{index};
      scalartext = (ischar(token) && isrow(token)) || ...
         (isstring(token) && isscalar(token));
      if scalartext && strcmpi(char(token), 'goto')
         value = true;
         if index < numel(varargin) && islogical(varargin{index+1}) && ...
               isscalar(varargin{index+1})
            index = index + 1;
            value = varargin{index};
         end
         if ~isempty(navigation) && navigation ~= value
            error('matfunclib:activate:conflictingGoto', ...
               'Conflicting goto requests must be resolved before activation.');
         end
         navigation = value;
         index = index + 1;
      else
         if index == numel(varargin)
            error('matfunclib:activate:missingValue', ...
               'Every activation option requires a value.');
         end
         args(count+(1:2)) = varargin(index+(0:1));
         count = count + 2;
         index = index + 2;
      end
   end
   % Validate the complete request before callers acquire any session state.
   parser = inputParser;
   parser.addRequired('name', @(x) (ischar(x) && isrow(x)) || ...
      (isstring(x) && isscalar(x)));
   parser.addParameter('except', {}, ...
      @(x) ischar(x) || isstring(x) || iscellstr(x));
   parser.addParameter('pathloc', '-end', ...
      @(x) (ischar(x) || isstring(x)) && ...
      any(strcmp(char(x), {'-begin','-end'})));
   parser.addParameter('silent', false, @(x) islogical(x) && isscalar(x));
   parser.addParameter('asproject', false, @(x) islogical(x) && isscalar(x));
   parser.addParameter('runsetup', true, @(x) islogical(x) && isscalar(x));
   parser.parse(name, args{1:count});
   options = parser.Results;
   options.name = char(options.name);
   options.except = cellstr(options.except);
   options.pathloc = char(options.pathloc);
   options.explicitPaths = ~all(ismember({'except','pathloc'}, ...
      parser.UsingDefaults));
   if options.asproject && any(strcmp(parser.UsingDefaults, 'pathloc'))
      options.pathloc = '-begin';
   end
   options.goto = ~isempty(navigation) && navigation;
end
