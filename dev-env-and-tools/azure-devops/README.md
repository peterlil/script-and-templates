# Azure DevOps Helpers

## Process

### Get all fields in the organization

```
https://<server>/<collection>/_apis/wit/fields?api-version=6.0
```

### Get all fields for a workitem type in a project

```
https://<server>/<collection>/<project>>/_apis/wit/workitemtypes/<workitem-type>>/fields?api-version=6.0
```

Examples of workitem -types:

- `feature`
- `user%20story`
- `task`