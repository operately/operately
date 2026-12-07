const React = require("react");

// Mock for @tabler/icons-react
const createMockIcon = (name) => {
  const component = (props) => {
    return React.createElement("svg", {
      ...props,
      "data-testid": `mock-icon-${name}`,
    });
  };
  component.displayName = name;
  return component;
};

// Keep each exported component stable across React renders.
module.exports = new Proxy(
  Object.create(null),
  {
    get: function (target, prop) {
      if (prop === "__esModule") {
        return true;
      }

      return (target[prop] ??= createMockIcon(prop));
    },
  },
);
