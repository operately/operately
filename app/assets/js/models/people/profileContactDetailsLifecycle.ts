import axios from "axios";
import { useRef } from "react";
import { useTranslation } from "react-i18next";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { showErrorToast } from "turboui";

import Api, { PeopleUpdateContactDetailsInput, ProfileContactMethod } from "@/api";
import { assertPresent } from "@/utils/assertions";

interface SaveContactDetails {
  input: PeopleUpdateContactDetailsInput;
  optimisticOrder?: ProfileContactMethod[];
}

export function useSaveProfileContactDetails(personId: string) {
  const { t } = useTranslation();
  const client = useQueryClient();
  const { queryKey } = Api.people.getContactDetailsQueryOptions({ id: personId });
  const policyKey = Api.companies.getContactPolicyQueryKey({});
  const policyStatusesKey = Api.companies.listContactPolicyStatusesQueryKey({});
  const saving = useRef(false);
  const { mutationFn: updateContactDetails } = Api.people.updateContactDetailsMutationOptions();
  assertPresent(updateContactDetails);

  const mutation = useMutation({
    mutationFn: ({ input }: SaveContactDetails, context) => updateContactDetails(input, context),
    onMutate: async ({ input, optimisticOrder }) => {
      await client.cancelQueries({ queryKey });
      const previous = client.getQueryData(queryKey);
      if (!optimisticOrder || !previous || previous.revision !== input.revision) return;

      const optimistic = client.setQueryData(queryKey, { ...previous, methods: optimisticOrder });
      return { previous, optimistic };
    },
    onSuccess: async (result) => {
      await client.cancelQueries({ queryKey });
      client.setQueryData(queryKey, result);
      void client.invalidateQueries({ queryKey: policyKey });
      void client.invalidateQueries({ queryKey: policyStatusesKey });
    },
    onError: (error, _variables, snapshot) => {
      if (snapshot) {
        client.setQueryData(queryKey, (current) => (current === snapshot.optimistic ? snapshot.previous : current));
      }

      const reason = axios.isAxiosError(error) ? error.response?.data?.details?.reason : undefined;
      const message =
        reason === "stale_revision"
          ? t("Contact details changed. Close the editor and try again.")
          : t("Could not save contact details.");
      showErrorToast(t("Error"), message);
      return client.invalidateQueries({ queryKey });
    },
  });

  async function save(variables: SaveContactDetails) {
    if (saving.current) return false;
    saving.current = true;
    try {
      await mutation.mutateAsync(variables);
      return true;
    } catch {
      return false;
    } finally {
      saving.current = false;
    }
  }

  return { save, isPending: mutation.isPending };
}
