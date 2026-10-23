% test_smooth
% These MATLAB compatibility tests use the installed Curve Fitting Toolbox.
% Its column output and short-window roundoff must not obscure the means.

%% test 5 y values (same as default span)
% The endpoints stay fixed as the centered windows shrink at each edge.
y = [42 7 34 5 9];
expected = [42; 83/3; 97/5; 16; 9];
returned = smooth(y);
assert(isequal(size(returned), size(expected)));
assert(all(abs(returned - expected) <= 8*eps(max(abs(y)))));

%% test x vector provided
% Explicit uniform coordinates must retain the default moving averages.
x = 1:5;
y = [42 7 34 5 9];
expected = [42; 83/3; 97/5; 16; 9];
returned = smooth(x, y);
assert(isequal(size(returned), size(expected)));
assert(all(abs(returned - expected) <= 8*eps(max(abs(y)))));

%% test span provided
% A three-point span changes the center without changing the edge means.
y = [42 7 34 5 9];
expected = [42; 83/3; 46/3; 16; 9];
returned = smooth(y, 3);
assert(isequal(size(returned), size(expected)));
assert(all(abs(returned - expected) <= 8*eps(max(abs(y)))));

%% test x vector & span provided
% Uniform coordinates must retain the explicit three-point averages.
x = 1:5;
y = [42 7 34 5 9];
expected = [42; 83/3; 46/3; 16; 9];
returned = smooth(x, y, 3);
assert(isequal(size(returned), size(expected)));
assert(all(abs(returned - expected) <= 8*eps(max(abs(y)))));

%% test method 'moving' provided
% Naming the default method must retain its five-point averages.
y = [42 7 34 5 9];
expected = [42; 83/3; 97/5; 16; 9];
returned = smooth(y, 'moving');
assert(isequal(size(returned), size(expected)));
assert(all(abs(returned - expected) <= 8*eps(max(abs(y)))));

%% test x vector & method 'moving' provided
% Naming the method with uniform coordinates must retain the same means.
x = 1:5;
y = [42 7 34 5 9];
expected = [42; 83/3; 97/5; 16; 9];
returned = smooth(x, y, 'moving');
assert(isequal(size(returned), size(expected)));
assert(all(abs(returned - expected) <= 8*eps(max(abs(y)))));

%% test span & method 'moving' provided
% The named method must honor the explicit three-point span.
y = [42 7 34 5 9];
expected = [42; 83/3; 46/3; 16; 9];
returned = smooth(y, 3, 'moving');
assert(isequal(size(returned), size(expected)));
assert(all(abs(returned - expected) <= 8*eps(max(abs(y)))));

%% test x vector, span & method 'moving' provided
% All explicit arguments must retain the same three-point averages.
x = 1:5;
y = [42 7 34 5 9];
expected = [42; 83/3; 46/3; 16; 9];
returned = smooth(x, y, 3, 'moving');
assert(isequal(size(returned), size(expected)));
assert(all(abs(returned - expected) <= 8*eps(max(abs(y)))));

%% test unknown method
% An unsupported method must raise the provider's specific error.
returned = '';
expected = 'curvefit:smooth:unrecognizedMethod';
try
   smooth([42 7 34 5 9], 'unknown-method');
catch exception
   returned = exception.identifier;
end
assert(isequal(returned, expected));
